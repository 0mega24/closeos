# Install

closeos builds disk images on your computer. You need no install there beyond a few common tools:

- `lua` and `luac`, 5.3 or newer
- `make`
- `git`, to get the source

```sh
git clone https://github.com/0mega24/closeos
cd closeos
make check
```

`make check` checks the syntax and runs the host tests. They use fake hardware, so they need no game.

In game you need a computer with a disk, or a microcontroller (see [Microcontrollers](guide.md#microcontrollers)).

Next: [build your first machine](first-machine.md).
