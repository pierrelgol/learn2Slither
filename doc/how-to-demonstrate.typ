#import "style.typ": *
#show: setup.with(table-breaks: true, base: 11pt, code: 8.5pt, "How to demonstrate it", "Every requirement of the subject, with a command or code, the expected result and why it proves the point")

#let req(title, body) = block(above: 1.15em, below: 0.4em, breakable: true)[
  #block(below: 0.5em, sticky: true, text(size: 11pt, weight: "bold", title))
  #body
]
#let expect(body) = block(above: 0.7em, below: 0.8em, inset: (left: 8pt), stroke: (left: 2pt + accent), body)

= Before the defence

#sh("brew install raylib            # or the raylib development package of the system
git clone <repository> snake && cd snake
zig build                      # Zig 0.17.1, creates zig-out/bin/snake
zig build test --summary all   # 68/68 tests passed
zig build test-window          # 3 display tests in a hidden window")

`./snake` in the repository is a link to the built program. Every command below starts from the root of the repository. Commands with `-seed` always give the same numbers, so the outputs shown here can be compared line by line.

*Tests by chapter.* The name of a test starts with the chapter it proves. One chapter runs alone with a filter:

#sh("zig build test -Dfilter=\"IV.1:\" --summary all")

#table(columns: (1fr, 1fr, 1fr, 1fr, 1fr, 1fr, 1fr, 1fr, 1fr), align: center,
  [*III:*], [*IV.1:*], [*IV.2:*], [*IV.3:*], [*IV.4:*], [*IV.5:*], [*IV.6:*], [*V:*], [*VI:*],
  [10], [16], [5], [4], [4], [14], [4], [9], [10],
)

These are the numbers of passing tests to expect. Each one includes the block of `src/tests.zig` that loads the test files. The tests quoted below are in `src/tests/`.

= Chapter III: general rules

#req("The program never quits unexpectedly")[
#sh("$ ./snake -sessions abc
snake: -sessions needs a number from 1 to 4294967295, got 'abc'
$ ./snake -visual off -load README.md
snake: this file is not a learn2slither model
$ ./snake -visual off -load models/missing.txt
snake: file not found
$ ./snake -visual off -sessions 1000000 -save models
snake: this path is a directory")
#expect[Each error is one clear line with exit code 1. The last command stops at once: the save path is tried before the training, so a long run is never lost to a typing mistake. The tests `III:` also play random sessions on all 36 board sizes and fill a board completely.]
]

#req("The work builds from a clone")[
#sh("$ git clone . /tmp/check && cd /tmp/check && zig build && ./snake -help")
#expect[The help text appears. The repository contains the board, the agent and the models. Nothing else is needed except Zig and raylib. Commit all the files first, since a clone contains only committed work.]
]

= Chapter IV.1: environment and board

#req("Board of 10 by 10, two green apples, one red apple, snake of 3 cells")[
#sh("$ ./snake -visual on -step-by-step")
#expect[The window shows a 10 by 10 grid, two green apples, one red apple and a blue snake of three cells with a lighter head. Press ESC and run the command again: everything has moved. The test below repeats this on 1,000 boards, and another one checks that every cell can receive a head or an apple.]
#snippet("../src/tests/board.zig", "        const board: Board = .init(10, generator.random());\n\n        try std.testing.expectEqual(2", "expectEqual(3, board.length);")
]

#req("Hitting a wall is game over")[
#snippet("../src/tests/board.zig", "    var top_left", "top_left.move(.left, random));")
#expect[A head in the top left corner dies upward and to the left. The same test does the bottom right corner. On screen, the terminal prints `Session 1/1: hit a wall`. An untrained snake shows it within a few tries: `./snake -visual on -sessions 10`.]
]

#req("Hitting its own tail is game over")[
#snippet("../src/tests/board.zig", "    var board = support.boardWithSnake(&.{ at(5, 5), at(5, 6), at(6, 6), at(6, 5) });", "board.move(.down, generator.random()));")
#expect[The snake forms a square. Moving right hits the body, and moving down hits the tip of the tail. Both end the session. The terminal prints `hit itself`.]
]

#req("A green apple adds one cell, a red apple removes one, and each is replaced")[
#snippet("../src/Board.zig", "        .green_apple => {", "self.placeApple(.red_apple, random);")
#expect[Green: the head advances and the tail stays. Red: the head advances and the tail is cut twice. `placeApple` puts the new apple in a random empty cell. To see it live, use step mode with a trained model and watch LENGTH in the panel. The tests check the length and the number of apples after each case.]
]

#req("Length 0 is game over")[
#snippet("../src/tests/board.zig", "    var board = support.boardWithSnake(&.{at(5, 5)});\n    board.set(at(4, 5), .red_apple);\n\n", "expectEqual(0, board.length);")
#expect[A snake of one cell eats a red apple and nothing is left. This is rare in a real session, so the test is the best proof.]
]

#req("The number of sessions is a command line parameter")[
#sh("$ ./snake -visual off -sessions 37
Game over, max length = 4, max duration = 31
Mean length = 3.1, sessions reaching length 10 = 0/37")
#expect[The last number is the count of sessions played. The other values change at each run, because no seed is given.]
]

#req("A graphical interface shows the board through time")[
#sh("$ ./snake -visual on -load models/10000sess.txt -dontlearn -seed 42")
#expect[The board is redrawn after each choice of the agent. With this seed the session ends at length 40 after 195 moves. The hidden-window test compares the pixels in the centre of the apples and the snake with the board, before and after a move.]
]

#req("The display speed can be configured, with a human-readable speed")[
#sh("$ ./snake -visual on -load models/10000sess.txt -dontlearn -speed 2")
#expect[Two moves per second. The UP and DOWN keys double or halve the speed during the game, between 1 and 60. The default is 8 moves per second, which is easy to follow.]
]

#req("A step-by-step mode exists")[
#sh("$ ./snake -visual on -load models/100sess.txt -step-by-step")
#snippet("../src/tests/board.zig", "    try std.testing.expect(!playback.shouldStep(1000));\n    playback.press(.space);", "try std.testing.expect(!playback.shouldStep(1000));\n\n")
#expect[Nothing moves until SPACE is pressed, and each press gives exactly one move. The P key enters or leaves this mode at any time.]
]

= Chapter IV.2: state

#req("The snake sees in four directions, printed as in the subject")[
#sh("$ ./snake -visual on -load models/100sess.txt -sessions 10 -dontlearn -step-by-step -seed 42
Load trained model from models/100sess.txt
  W
  0
  R
  0
  0
  0
  0
  0
  0
WSH00000000W
  0
  W")
#expect[This is the first view of that seeded run. Compare it with the window: the cells that are lit are exactly the cells printed. The first test of IV.2 rebuilds the board of the subject's figure and compares the output character by character.]
]

#req("Only visible information reaches the agent (penalty of -42 otherwise)")[
#snippet("../src/tests/state.zig", "                if (position.row != head.row", "altered_board.set(position, .red_apple);\n                }")
#expect[This is the strongest proof. On 1,000 random boards, the test fills every cell outside the two lines of the head with red apples. The vision and the state must stay the same. In the code, the only thing the agent receives is `State`, one byte with four symbols:]
#snippet("../src/messages.zig", "pub const State", "right: Sight,\n};")
]

= Chapter IV.3: action

#req("Four actions, chosen from the state only")[
#snippet("../src/Agent.zig", "pub fn chooseAction", "return self.bestAction(state, random);\n}")
#expect[The signature is the proof: the function receives the Q-table, the state and a random source. It has no board, no position and no length. `Action` has four values: up, left, down and right. A test checks both facts.]
]

#req("The terminal shows the vision and the action")[
#sh("DOWN

  W
  0
  R
  0
  0
  0
  0
  0
  0
  S
W0H00000000W
  W")
#expect[This follows the view above after one press of SPACE. The action is printed, then the new view. The head went down one row, and the old head position is now an `S` above it. The board itself stays in the window, as the subject asks.]
]

= Chapter IV.4: rewards

#req("Positive and negative rewards")[
#snippet("../src/interpreter.zig", "pub const green_apple_reward", "game_over_reward: Reward = -100;")
#expect[The order follows the suggestion of the subject: a positive reward for green, a small negative one for nothing, a larger one for red, and the largest for a game over. The interpreter computes the reward from the event, as in the diagram of IV.6.]
]

#req("A reward changes the next choice in the same situation")[
#snippet("../src/tests/rewards.zig", "    agent.learn(state, .left, interpreter.green_apple_reward, null);", "chooseAction(state, generator.random()) != .left);\n    }")
#expect[After one reward the agent always goes left in this state. After one penalty it never does.]
]

#req("The goal: length 10 or more, and a long life")[
#sh("$ ./snake -visual off -load models/10000sess.txt -dontlearn -sessions 100 -seed 42
Load trained model from models/10000sess.txt
Game over, max length = 41, max duration = 360
Mean length = 25.2, sessions reaching length 10 = 99/100")
#expect[99 sessions out of 100 reach the goal, and the mean length is 25. The test asks for at least 950 out of 1,000.]
]

= Chapter IV.5: Q-learning

#req("A Q function evaluates each action in each state")[
#sh("$ sed -n 16p models/10000sess.txt
0.585808 -9.432577 -79.41089 -74.581345")
#expect[This is row 14 of the Q-table, the state of the subject's figure: green apple above, clear on the left, danger below and on the right. The four numbers are up, left, down and right. Up is the best, as in the subject. The model is this table of 256 rows and nothing else. During a session the panel shows the four values live, with the best in green.]
]

#req("The Q function is updated after each action")[
#snippet("../src/Agent.zig", "    const target", "(target - q_value.*);")
#expect[This is the Q-learning formula, with $alpha = 0.1$ and $gamma = 0.95$. The tests check exact values: from 2, with a reward of 10 and a best next value of 4, the result is 3.18. They also check that a game over has no future and that one update changes one cell.]
]

#req("Different update approaches")[
#sh("$ ./snake -visual off -sessions 1000 -update expected-sarsa -save /tmp/sarsa.txt
$ head -1 /tmp/sarsa.txt
learn2slither expected-sarsa 1000")
#expect[The second rule averages over the random moves instead of assuming the best one. The folder contains one model trained this way.]
]

#req("Exploration and exploitation")[
#sh("$ ./snake -visual on -sessions 20 -speed 60")
#expect[EXPLORATION in the panel starts at 100 % and falls at each session: 83 %, 71 %, 63 %, and so on. The formula is $5 / (5 + "sessions")$. The test draws 4,000 actions from a new agent and checks that all four appear often, even though one has a better value.]
]

#req("Iterative learning")[
#sh("$ ./snake -visual off -sessions 1000 -seed 1
Game over, max length = 51, max duration = 416
Mean length = 13.9, sessions reaching length 10 = 634/1000")
#expect[The sessions follow each other with the same table. The mean of 13.9 includes the first weak sessions. The test compares the first 100 sessions with the next 2,000: the mean must be more than three times higher.]
]

#req("Export and import a model")[
#sh("$ ./snake -visual off -load models/100sess.txt -sessions 900 -seed 3 -save /tmp/more.txt
Load trained model from models/100sess.txt
Game over, max length = 43, max duration = 345
Mean length = 14.7, sessions reaching length 10 = 624/900
Save learning state in /tmp/more.txt
$ head -1 /tmp/more.txt
learn2slither q-learning 1000")
#snippet("../src/tests/q_learning.zig", "    try agent.save(support.io, path);", "support.gpa, path));")
#expect[Training continued from 100 to 1,000 sessions. The session count is part of the file, so exploration continues at the right rate. A test saves an agent, loads it and compares every value.]
]

#req("Export at any time")[
#sh("$ ./snake -visual on -load models/100sess.txt        # press S during the session
Save learning state in models/snapshot.txt")
#expect[S writes the current state to the `-save` path, or to `models/snapshot.txt` without that option. If the file cannot be written, a message appears and the game continues.]
]

#req("Exploitation without learning")[
#sh("$ ./snake -visual off -load models/100sess.txt -dontlearn -sessions 10 -save /tmp/same.txt
$ cmp /tmp/same.txt models/100sess.txt && echo identical
identical")
#snippet("../src/tests/q_learning.zig", "    const agent_before = agent;", "expectEqual(agent_before, agent);")
#expect[After ten sessions the model is the same, byte for byte. Without `-dontlearn` the same command gives a different file, with 110 sessions in its first line.]
]

#req("Training without display or terminal output")[
#sh("$ time ./snake -visual off -sessions 1000 -seed 1")
#expect[Only the summary is printed. The run takes about a quarter of a second on the development machine. The same training on screen at 8 moves per second would take hours.]
]

= Chapter IV.6: technical structure

#req("Environment, interpreter and agent are separate modules")[
#sh("$ grep -h @import src/Agent.zig src/Board.zig src/interpreter.zig | sort | uniq -c
   1 const Action = @import(\"messages.zig\").Action;
   1 const Board = @import(\"Board.zig\");
   2 const messages = @import(\"messages.zig\");
   3 const std = @import(\"std\");")
#expect[`Board.zig` is imported once, by the interpreter. The agent imports only the messages. The tests `IV.6:` fail if one of these modules imports a forbidden one.]
]

= Chapter V: turn-in

#req("A models folder with at least 1, 10 and 100 sessions")[
#sh("$ grep -h learn2slither models/*.txt
learn2slither expected-sarsa 10000
learn2slither q-learning 10000
learn2slither q-learning 1000
learn2slither q-learning 100
learn2slither q-learning 10
learn2slither q-learning 1")
#expect[Six models, each with its rule and its number of sessions. Every file can be rebuilt with the seed given in the README:]
#sh("$ ./snake -visual off -sessions 10 -seed 14 -save /tmp/10sess.txt
$ cmp /tmp/10sess.txt models/10sess.txt && echo identical
identical")
]

#req("The models show how the snake learns")[
#sh("$ for n in 1 10 100 1000 10000; do
    ./snake -visual off -load models/${n}sess.txt -dontlearn -sessions 100 -seed 42
  done")
#table(columns: (1.4fr, 1fr, 1fr, 1fr, 1fr, 1fr), align: center,
  [*Sessions of training*], [*1*], [*10*], [*100*], [*1,000*], [*10,000*],
  [Max length], [5], [5], [25], [49], [41],
  [Mean length], [3.1], [3.1], [8.0], [24.5], [25.2],
  [Reach length 10], [0], [0], [30], [93], [99],
)
#expect[Say it openly: 1 and 10 sessions look the same, because an untrained snake dies after a few moves and 10 sessions teach it very little. The progress is clear from 100 sessions.]
]

#req("The command lines of the subject")[
#sh("$ ./snake -sessions 10 -save models/10sess.txt -visual off
$ ./snake -visual on -load models/100sess.txt -sessions 10 -dontlearn -step-by-step
$ ./snake -visual on -load models/1000sess.txt")
#expect[All three work as written. The first one replaces the delivered model, so use another file name during the defence. With `-seed 42` the second one ends with `max length = 13, max duration = 117`, and the third with `max length = 20, max duration = 138`.]
]

= Chapter VI: bonuses

#req("Lengths of 15, 20, 25, 30 and 35")[
#sh("$ ./snake -visual on -load models/10000sess.txt -dontlearn -seed 42 -speed 30
Session 1/1: hit itself, max length = 40, duration = 195")
#expect[This seed was chosen because it shows a length of 40 in one session. Over 1,000 sessions with seed 42, the shares are 92 %, 77 %, 49 %, 23 % and 8 % for the five lengths. Without a seed, run 100 sessions: length 35 is then almost certain to appear. The test requires at least 50 sessions out of 1,000 for each length.]
]

#req("A display with lobby, configuration panel, results and statistics")[
#sh("$ ./snake")
#grid(columns: (1fr, 1fr), gutter: 10pt, image("images/lobby.png"), image("images/results.png"))
#snippet("../src/tests/bonus.zig", "    for (0..5) |_| {\n        _ = lobby.press(.down);", "expect(lobby.config.is_step_by_step);")
#expect[UP and DOWN select a row, LEFT and RIGHT change it, ENTER starts. The lobby sets the model, sessions, board size, speed, learning and step mode. After the last session the results show one bar per session (or per group above 240 sessions) and how many reached each length. ENTER returns to the lobby. The tests press these keys and check each setting and its limits.]
]

#req("The board size is an argument, and the same models play on it")[
#sh("$ ./snake -visual on -load models/10000sess.txt -dontlearn -seed 42 -size 20
$ ./snake -visual off -load models/10000sess.txt -dontlearn -seed 42 -size 20 -sessions 100
Load trained model from models/10000sess.txt
Game over, max length = 79, max duration = 2036
Mean length = 45.3, sessions reaching length 10 = 99/100")
#expect[The model was trained on 10 by 10 only. It works on other sizes because the state never contains a distance or a size. With `-size 8` the same command gives a mean of 20.4. Sizes go from 5 to 40, and the test plays on 8, 10, 15, 20 and 30.]
]

= Requirement to test

Every requirement with the test that proves it. The file name is the one in `src/tests/`, and `window` is `src/window_tests.zig`.

#table(columns: (auto, 1.25fr, 1.6fr, auto),
  [*Part*], [*Requirement*], [*Test name after the chapter*], [*File*],
  [III], [Clean errors], [invalid arguments end with a message and exit code 1], [general],
  [III], [No crash in play], [random play never crashes on any board size], [general],
  [IV.1], [10 by 10 board], [the default board is 10 by 10], [board],
  [IV.1], [Apples and snake at start], [a new board has two green apples, one red apple and a contiguous snake of 3], [board],
  [IV.1], [Random placement], [snakes and apples can start in every cell], [board],
  [IV.1], [Wall], [hitting any of the four walls is game over], [board],
  [IV.1], [Tail], [hitting its own body or tail tip is game over], [board],
  [IV.1], [Green apple], [a green apple adds one cell and is replaced], [board],
  [IV.1], [Red apple], [a red apple removes one cell and is replaced], [board],
  [IV.1], [Length 0], [a red apple eaten at length 1 is game over], [board],
  [IV.1], [Session ends], [a game over ends the session], [board],
  [IV.1], [Session count], [the command line defines the number of sessions], [board],
  [IV.1], [Graphical board], [the window shows green apples, the red apple and a blue snake, move after move], [window],
  [IV.1], [Speed], [the display speed is configurable and readable by default], [board],
  [IV.1], [Step by step], [step by step waits for one key press per move], [board],
  [IV.2], [Vision output], [the vision matches the figure of the subject], [state],
  [IV.2], [No hidden information], [nothing outside the four directions changes the vision or the state], [state],
  [IV.3], [Four actions], [the agent has exactly four actions: up, left, down, right], [action],
  [IV.3], [State only], [the decision depends on the state only], [action],
  [IV.3], [Terminal output], [the terminal shows the vision, the action, then the new vision], [action],
  [IV.4], [Reward signs], [every event has the reward sign and order suggested by the subject], [rewards],
  [IV.4], [Reward effect], [a reward changes the chance of repeating the action in the same state], [rewards],
  [IV.4], [Length 10], [the trained snake reaches the goal of 10 cells and survives], [rewards],
  [IV.5], [Q-table], [the Q-table holds one value per state and action], [q_learning],
  [IV.5], [Update], [Q-learning moves the value toward reward plus discounted best future value], [q_learning],
  [IV.5], [Alternate update], [expected SARSA is the alternate rule and averages over exploration], [q_learning],
  [IV.5], [Exploration], [exploration starts fully random and decays with the sessions], [q_learning],
  [IV.5], [Iterations], [sessions follow each other and improve the same Q-table], [q_learning],
  [IV.5], [Export and import], [an exported model restores the exact learning state], [q_learning],
  [IV.5], [Export at any time], [the S key exports the model at any time and a failed export keeps the game running], [q_learning],
  [IV.5], [No learning], [without learning the agent never explores and never changes], [q_learning],
  [IV.5], [No display], [without a display the terminal only shows the summary], [q_learning],
  [IV.6], [Modules], [the agent knows only states, rewards and actions], [structure],
  [V], [Models folder], [the models folder holds models trained with 1, 10, 100 and more sessions], [turn_in],
  [V], [Progress], [models with more training perform better without learning], [turn_in],
  [V], [Subject commands], [the training command line of the subject saves a model], [turn_in],
  [VI], [Lengths], [the best model reaches lengths 15, 20, 25, 30 and 35], [bonus],
  [VI], [Lobby and settings], [the lobby configures every setting and starts a game], [bonus],
  [VI], [Results], [the results count every session], [bonus],
  [VI], [Board size], [the same model plays on every board size], [bonus],
)

= A ten-minute order

+ `zig build test --summary all`, then `zig build test-window`: all requirements at once (III to VI).
+ `./snake`: lobby, choose `models/1sess.txt`, start. The snake dies at once.
+ The second command of the subject, in step mode: compare window and terminal (IV.2, IV.3), and read the Q-values (IV.5).
+ The loop over the five models: the snake learns (V).
+ `-dontlearn` with `cmp`: the model does not change (IV.5).
+ The seeded run to length 40, then `-size 20` (VI).

*Likely questions.* _Why not a neural network?_ The state has 256 values, so a table is exact, fast and readable. _Why does it die?_ It cannot see dead ends. _Why is a session sometimes "stalled"?_ The same view gives the same choice, so a snake can circle. The program stops it after 500 moves without a green apple.
