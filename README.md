# learn2Slither

A snake that learns to play with Q-learning. It decides only from what it sees in four directions.

## Build

Needs Zig 0.17.1 and raylib (`brew install raylib`, or your distribution's raylib development package).

```sh
zig build
./snake
```

`./snake` is a link to `zig-out/bin/snake`. Without options it opens the lobby. `./snake -help` lists every option.

## Use

```sh
./snake -sessions 10 -save models/mine.txt -visual off
./snake -visual on -load models/100sess.txt -sessions 10 -dontlearn -step-by-step
./snake -visual on -load models/1000sess.txt
./snake -visual on -load models/10000sess.txt -dontlearn -size 20
```

## Test

```sh
zig build test
zig build test-window
```

`test-window` draws in a hidden window, so it needs a graphical session.

## Documentation

- `doc/how-it-works.pdf` explains the design and the learning.
- `doc/how-to-demonstrate.pdf` proves each requirement with a command or a test.

Rebuild them with `typst compile --root . doc/how-it-works.typ`.

## Models

The seeds were selected among 40 per training length, so these models are better than an average run.

Each file is reproduced by one command: `./snake -visual off -sessions N -seed S -update RULE -save FILE`.

| File | Sessions | Seed | Rule |
| --- | --- | --- | --- |
| `models/1sess.txt` | 1 | 14 | q-learning |
| `models/10sess.txt` | 10 | 14 | q-learning |
| `models/100sess.txt` | 100 | 14 | q-learning |
| `models/1000sess.txt` | 1000 | 26 | q-learning |
| `models/10000sess.txt` | 10000 | 11 | q-learning |
| `models/10000sess-expected-sarsa.txt` | 10000 | 11 | expected-sarsa |
