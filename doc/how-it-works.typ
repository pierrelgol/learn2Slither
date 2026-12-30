#import "style.typ": *
#show: setup.with(code-breaks: true, base: 11pt, code: 8.5pt, "How it works", "A snake that learns from what it sees, in Zig with a Q-table")

= The idea in one page

A snake moves on a 10 by 10 board with two green apples and one red apple. Nobody tells it how to play. After each move it receives a number, the reward: good for a green apple, bad for a red one, very bad for a game over. It remembers, for every situation it has met, how well each of the four moves turned out. After a few thousand sessions it reaches a length of about 24 cells on average.

The memory is a table of 256 rows and 4 columns. A row is a *state*, meaning what the snake sees. A column is an *action*. Each cell holds a Q-value, an estimate of the total reward that follows from taking this action in this state. Playing well means reading the row of the current state and taking the column with the highest value. Learning means correcting one cell after each move.

#figure(
  {
    set text(size: 9pt)
    let node(title, detail) = box(fill: soft, stroke: 0.8pt + accent, radius: 4pt, inset: 8pt, width: 4.2cm, align(center)[*#title* \ #text(size: 8pt, fill: muted, detail)])
    grid(
      columns: (4.2cm, 1fr, 4.2cm, 1fr, 4.2cm), align: center + horizon,
      node("Environment", "Board.zig"), [board, event \ $-->$], node("Interpreter", "interpreter.zig"), [state, reward \ $-->$], node("Agent", "Agent.zig"),
    )
    v(-2pt)
    align(center)[$<--$ #h(4pt) action: up, left, down or right #h(4pt) $<--$]
  },
  caption: [The three modules required by chapter IV.6 and the messages between them.],
)

The code follows this diagram. The state, the reward and the action are defined in `messages.zig`, and each module sees only the messages it needs. The agent never imports the board, so it cannot use anything the snake does not see.

#table(
  columns: (auto, 1fr),
  [*File*], [*Role*],
  [`Board.zig`], [The rules: cells, snake, apples, moves, game over],
  [`interpreter.zig`], [Turns the board into a vision, a state and a reward],
  [`Agent.zig`], [The Q-table: choose, learn, save, load],
  [`messages.zig`], [`Action`, `State` and `Reward`, shared by the modules],
  [`Session.zig`], [One game: connects the three modules for each move],
  [`Statistics.zig`], [Best length, mean length and duration over the sessions],
  [`App.zig`, `main.zig`], [Runs the sessions, prints, saves, reports errors],
  [`Config.zig`], [Command line options],
  [`Lobby.zig`, `Playback.zig`, `display.zig`], [Lobby state, speed and step mode, raylib drawing],
)

= One move, from start to end

`Session.step` is the centre of the program. It reads like the diagram: look, choose, move, reward, learn.

#snippet("../src/Session.zig", "pub fn step", "self.hunger >= self.hungerLimit()) {\n        self.maybe_ending = .stalled;\n    }\n}")

#block(breakable: false)[
*The figure of the subject as an example.* The head is on the right edge, 7 cells below the top. The snake sees this:

#table(columns: (auto, 1fr, auto, auto),
  [*Direction*], [*Cells seen from the head*], [*Symbol*], [*Value*],
  [up], [`0 0 0 R G 0 0 W`], [`green_apple`], [2],
  [left], [`0 0 0 0 0 0 0 0 0 W`], [`clear`], [3],
  [down], [`S 0 W`], [`danger`], [0],
  [right], [`W`], [`danger`], [0],
)
]

The state number is $2 + 3 times 4 + 0 times 16 + 0 times 64 = 14$. Row 14 of the 10,000-session model holds 0.6 for up, -9.4 for left, -79.4 for down and -74.6 for right. The snake goes up, as in the subject. Nothing is eaten, so the reward is -1. The session then looks again and corrects the value of "up" in row 14.

Two details of the code matter.

*A game over has no future.* When the session ends, the agent learns with `null` instead of a next state. The value of the fatal move then moves toward the penalty alone.

*A stalled session is stopped.* A snake that sees only four lines can walk in circles for ever, because the same view always gives the same decision. After 5 times the number of cells without a green apple (500 moves on the default board), the session stops. This is not a game over from the subject, so the agent gets no penalty for it. With the 10,000-session model it happens in about 1 session in 100.

= The board

The board keeps two views of the same facts. `cells` is the grid, used to answer "what is at this position?" at once. `segments` is the list of snake positions from head to tail, used to know which cell to free when the snake moves. Both are fixed arrays sized for the largest board, 40 by 40, so a board needs no memory allocation and can be copied like a number.

#snippet("../src/Board.zig", "pub fn move", "return .ate_red_apple;\n        },\n    }\n}")

The function returns an `Event` and knows nothing about rewards. Each branch is one rule of the subject:

- *Wall or body*: nothing moves, the event is a game over. The tail tip counts as body even though it was about to move away. The subject says that touching the tail ends the session, and the snake sees an `S` there.
- *Empty*: the head advances and the tail follows, so the length stays the same.
- *Green apple*: the head advances and the tail stays, so the length grows by 1.
- *Red apple*: the head advances and the tail is cut twice, so the length shrinks by 1. At length 1 nothing is left, which is the third kind of game over.

Moving the snake is two small operations. Advancing the head shifts the list by one place, and cutting the tail frees one cell:

#snippet("../src/Board.zig", "fn pushHead", "self.set(self.segments[self.length], .empty);\n}")

New apples go to a random empty cell. The function counts the empty cells, draws a number, and walks to that cell. Every empty cell has the same chance, and the search always ends, even on an almost full board. If no cell is empty, no apple is placed.

The starting snake is a random walk of three cells. A candidate next to the last segment is accepted when it is inside the board and free, so the snake is always contiguous and can be straight or bent.

= What the snake sees

From its head, the snake sees four straight lines up to the wall. The interpreter casts one ray per direction and stores the cells it meets. The terminal output is these four rays and nothing else:

#grid(columns: (1fr, 1.35fr), gutter: 14pt,
  sh("          W\n          0\n          0\n          G\n          R\n          0\n          0\n          0\nW000000000HW\n          S\n          0\n          W"),
  [
    This is the figure of the subject, and a test compares the program output with it character by character.

    - `W` wall, `H` head, `S` body
    - `G` green apple, `R` red apple, `0` empty

    In the source, each `Cell` value is its letter: `.wall = 'W'`. Printing a cell needs no conversion table.

    The window lights up the same cells, so an evaluator can check at any moment that the terminal, the window and the agent agree.
  ])

== From vision to state

The full vision has far too many combinations for a table. The state keeps one symbol per direction:

#table(columns: (auto, 1fr),
  [*Symbol*], [*Meaning, for one direction*],
  [`danger`], [The next cell is a wall or the body. Moving there is a game over.],
  [`red_apple`], [The next cell is a red apple.],
  [`green_apple`], [A green apple is visible on this line before any body segment.],
  [`clear`], [None of the above.],
)

#snippet("../src/interpreter.zig", "fn sight", "unreachable;\n    }")

A body segment hides the apple behind it, because walking straight to that apple would be fatal. The final `unreachable` is safe since every ray ends with a wall.

Four symbols need 2 bits, and four directions make 8 bits. The state is therefore exactly one byte, and this byte is the row number in the Q-table:

#snippet("../src/messages.zig", "pub const Sight", "right: Sight,\n};")

== Why so few states

Distances could be added to the state. Eight encodings were compared before this one was chosen, from 256 to 38,416 possible states, each trained on up to 100,000 sessions. The largest gained about 3 cells of mean length at best on the 10 by 10 board. It learned more slowly, and with some settings it failed on a 20 by 20 board.

The small state has three practical advantages. It learns fast, because every row is visited often. It does not contain the board size, so a model works on any board. And the whole model can be read and explained by a person.

It also has a limit: the snake cannot see that it is entering a dead end. Most sessions end this way, with a long snake closing on itself.

= Rewards

#table(columns: (1fr, auto, 1.6fr),
  [*Event*], [*Reward*], [*Reason*],
  [Green apple], [+10], [The goal],
  [Nothing eaten], [-1], [A small cost per move, so shorter paths are better],
  [Red apple], [-10], [As bad as a green apple is good],
  [Game over], [-100], [Worse than any detour],
)

The interpreter owns this table (`rewardFor`). The cost of -1 also breaks circles during training. Each useless lap lowers the values of the moves that form it, until another move becomes better.

= Learning

== The Q-learning rule

After each move the agent compares what it expected with what happened, and corrects a part of the difference:

$ Q(s, a) <- Q(s, a) + alpha [ r + gamma max_(a') Q(s', a') - Q(s, a) ] $

- $s$ and $a$ are the state and the action, $r$ is the reward, $s'$ is the state after the move.
- $alpha = 0.1$ is the learning rate. One surprise changes the value by 10 %, so a single unlucky move does not erase the past.
- $gamma = 0.95$ is the discount. A reward ten moves away still counts for $0.95^10 approx 60 %$, so the snake learns to walk toward an apple before touching it.

#snippet("../src/Agent.zig", "pub fn learn", "(target - q_value.*);\n}")

*Example.* The value is 2, the snake eats a green apple (+10), and the best value of the next state is 4. The target is $10 + 0.95 times 4 = 13.8$. The new value is $2 + 0.1 times (13.8 - 2) = 3.18$. A test checks this exact case.

*Why it works backward.* At first only the last move before an apple gains value. The next time, the move before it sees a better next state and gains value too. The information travels backward, one move per visit.

== An alternate rule: expected SARSA

The subject allows models with other update strategies. The option `-update expected-sarsa` changes one term. Instead of assuming that the next move will be the best one, it uses the average over what the agent will really do, including its random moves:

$ "future" = (1 - epsilon) max_(a') Q(s', a') + epsilon "mean"_(a') Q(s', a') $

#snippet("../src/Agent.zig", "fn futureValue", "self.explorationRate()),\n    };\n}")

This rule is more careful while exploration is high. When $epsilon$ approaches 0, both rules become the same, and the two 10,000-session models play equally well (mean length 24.4 and 24.3).

== Exploration and exploitation

If the snake always took the best known move, it would repeat the first thing that worked. With probability $epsilon$ it plays at random instead. This probability falls as sessions accumulate:

$ epsilon = 5 / (5 + "sessions") $

#let bars(rows, maximum, unit: "") = grid(columns: (3.4cm, 1fr), row-gutter: 5pt, align: (right + horizon, left + horizon), column-gutter: 8pt,
  ..rows.map(((label, value, shown)) => (text(size: 9pt, label), box(height: 11pt, stack(dir: ltr, spacing: 5pt, rect(width: calc.max(value / maximum * 9cm, 1pt), height: 10pt, fill: accent), text(size: 9pt, shown + unit))))).flatten())

#figure(bars((("new agent", 100, "100"), ("5 sessions", 50, "50"), ("10 sessions", 33.3, "33.3"), ("100 sessions", 4.8, "4.8"), ("1,000 sessions", 0.5, "0.5"), ("10,000 sessions", 0.05, "0.05")), 100, unit: " %"), caption: [Share of random moves during training.])

#snippet("../src/Agent.zig", "pub fn chooseAction", "return self.bestAction(state, random);\n}")

The rate depends only on the number of sessions stored in the model. Training that stops and resumes from a file therefore continues at the right rate. With `-dontlearn` the rate is 0. Equal values are decided at random, so an untrained snake does not always go up.

== Reading a learned row

This is a row of `models/10000sess.txt`. There is danger above, a green apple is visible on the right, and the other two sides are clear:

#table(columns: (1fr, 1fr, 1fr, 1fr), align: center,
  [*up*], [*left*], [*down*], [*right*],
  [-34.4], [-7.8], [-8.1], [*2.4*],
)

The snake goes right. Going up is a certain game over, yet its value is not -100. The snake tried it only a few times, and each try moved the value by 10 %. The order of the values is what decides, not their exact size.

= Results

Each model played 1,000 sessions without learning on the 10 by 10 board with seed 42.

#figure(bars((("1 session", 3.0, "3.0"), ("10 sessions", 3.1, "3.1"), ("100 sessions", 8.1, "8.1"), ("1,000 sessions", 24.5, "24.5"), ("10,000 sessions", 24.4, "24.4"), ("10,000 exp. SARSA", 24.3, "24.3")), 25), caption: [Mean of the maximum length reached in a session.])

Ten sessions are not enough: an untrained snake dies after a few moves, so only 15 of the 256 rows have been touched. After 100 sessions it is 71 rows, and the snake finds apples. After 1,000 sessions it is 140, close to all the situations that occur in practice, and more training only makes the result steadier: 98.0 % of sessions reach length 10 with the 10,000-session model, against 95.3 % with the 1,000-session model.

The same 10,000-session model on other board sizes, again over 1,000 sessions:

#table(columns: (auto, 1fr, 1fr, 1fr, 1fr, 1fr, 1fr, 1fr), align: center,
  [*Board*], [*Mean*], [*10+*], [*15+*], [*20+*], [*25+*], [*30+*], [*35+*],
  [8 x 8], [20.4], [97 %], [87 %], [54 %], [24 %], [6 %], [2 %],
  [10 x 10], [24.4], [98 %], [92 %], [77 %], [49 %], [23 %], [8 %],
  [20 x 20], [46.1], [100 %], [99 %], [97 %], [94 %], [90 %], [83 %],
  [30 x 30], [68.0], [100 %], [99 %], [99 %], [98 %], [97 %], [95 %],
)

*Choice of seeds.* Training is random, and two runs of the same length do not give the same quality. The delivered models come from good seeds among 40 per training length. The seeds are in the README, and each model can be rebuilt byte for byte.

= The model file

A model is one text file. The first line holds the format name, the update rule and the number of sessions. The next 256 lines are the rows of the Q-table, in state order. This is everything the agent knows.

#sh("learn2slither q-learning 10000\n-99.99997 -99.99997 -99.99997 -99.99997\n-47.5905 -61.257954 -61.257954 -65.13216\n...")

- *Export* happens at the end of a run with `-save`, or at any time with the S key.
- *Safe writing.* The file is first written under a temporary name, then renamed. A crash cannot leave half a model. The path is also tested before training starts, without touching an existing model, so a typing mistake does not waste a long run.
#snippet("../src/Agent.zig", "pub fn save", "try atomic_file.replace(io);\n}")

- *Safe reading.* The loader checks the header, the rule, the number of values and their size. A damaged file gives a clear message, never a crash.
- *`-dontlearn`* makes `learn` return at once and sets exploration to 0. The agent plays its best known moves and the table cannot change.

= The program around the agent

#grid(columns: (1fr, 1fr), gutter: 10pt,
  figure(image("images/lobby.png"), caption: [The lobby and its settings.]),
  figure(image("images/game.png"), caption: [A session. Lit cells are what the snake sees.]),
)

Without options the program opens the lobby. `Lobby.zig` holds the selected row and the settings, and `Playback.zig` decides when the next move happens. Neither draws anything, so tests can press their keys without a window. Only `display.zig` calls raylib.

#table(columns: (auto, 1fr),
  [*Option*], [*Effect*],
  [`-sessions N`], [Number of sessions, 1 by default],
  [`-load PATH`, `-save PATH`], [Start from a model, write the model at the end],
  [`-visual on|off`], [Window and terminal output, on by default],
  [`-dontlearn`], [Play without exploring or changing the model],
  [`-step-by-step`], [One move per press of SPACE],
  [`-speed N`], [Moves per second, 1 to 60, 8 by default],
  [`-size N`], [Board size, 5 to 40, 10 by default],
  [`-update RULE`], [`q-learning` or `expected-sarsa`],
  [`-seed N`], [Same seed, same run: useful to repeat a demonstration],
  [`-lobby`, `-help`], [Open the lobby with the other options applied, list the options],
)

`Config.parse` checks each value before anything starts. A wrong option gives one line of explanation and exit code 1.

During a session the panel shows the length, the duration, the exploration rate and the four Q-values of the current state. The best one is green: it is the move the agent makes when it does not explore.

After the last session, the results screen shows the length of each session (averaged in groups above 240 sessions), the best and mean length, the longest duration, and how many sessions reached 10, 15, 20, 25, 30 and 35 cells.

#figure(image("images/results.png", width: 62%), caption: [The results of ten sessions.])

The speed is a question of time. Each frame adds its duration to a counter, and a move happens when the counter reaches the length of one step. In step mode only SPACE counts. The last line limits the counter, so a slow frame does not cause a burst of moves.

#snippet("../src/Playback.zig", "pub fn shouldStep", "return true;\n}")

With `-visual off` the same `Session.step` runs in a tight loop with no drawing and no vision output. A thousand training sessions take a fraction of a second.

= How it is verified

Every requirement has at least one test, and its name starts with the chapter of the subject, for example `IV.1: a green apple adds one cell and is replaced`. The tests work at three levels:

+ *Rules*: small boards built by hand, one move, exact result.
+ *Behaviour*: thousands of random sessions on all sizes from 5 to 40, and the delivered models measured on seeded sessions.
+ *Program*: the real executable run with the command lines of the subject, with its output and exit code compared.

Three more tests draw in a hidden window and compare the pixel colours of apples and snake with the board.

The tests were themselves tested. 107 small faults were introduced in the code, one at a time. The first version of the tests missed 30 of them. Tests were added for the faults that broke a rule, and 21 of the missed faults were then replayed: all were caught.

== Known limits

- A session can still end early when the snake closes on itself, since dead ends are not visible in the state.
- Length 35 on a 10 by 10 board is reached in about 8 % of sessions, so a short demonstration may not show it.
- The project was built and tested on macOS only. Linux needs Zig 0.17.1 and the raylib development package.

= Questions an evaluator may ask

*Why is it Q-learning and not a set of rules?* No file says "avoid walls" or "go to the green apple". The program contains only the reward table and the update formula. An untrained agent plays at random, and the same code plays well after training. The knowledge is in the model file only.

*Does the agent use its length or its position?* No. `chooseAction` receives one byte with four symbols. The counters for length, duration and hunger belong to the session and are never passed to the agent.

*Why is the penalty of a game over so large?* With a small penalty, risking a crash for an apple could be worth it. At -100, one crash costs as much as ten green apples.

*Why does the same model work on a larger board?* The state says what is next to the head and where an apple is visible. It never says how far. The situations on a 20 by 20 board are therefore the ones the snake already knows.

*Why are only about 140 rows of 256 used?* The segment behind the head is always next to it, so at least one direction is `danger` unless the snake has length 1. All the rows without any danger, 81 of them, almost never occur. Others are impossible, such as a red apple on two sides at once.

*What would make it better?* A state that says whether a direction leads to a closed area. Four straight lines do not give enough information for that, and the subject forbids giving more.

= Words used

#table(columns: (auto, 1fr),
  [*Word*], [*Meaning here*],
  [Session], [One game, from a new board to a game over, a stall or an interruption],
  [State], [One byte: what the snake sees in the four directions],
  [Action], [Up, left, down or right],
  [Reward], [The number received after each move],
  [Q-value], [The estimated total reward of an action in a state],
  [Policy], [The way actions are chosen: random with probability $epsilon$, otherwise the best Q-value],
  [Episode duration], [The number of moves of a session, printed as "duration"],
  [Model], [A text file with the 256 rows of the Q-table, the rule and the session count],
)
