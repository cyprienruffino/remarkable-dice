# Developing Dice & Life

## Building

Clone with its submodule (`git clone --recursive`), then, in the dev shell
of [reNix-devtools](https://github.com/cyprienruffino/reNix-devtools)
(`nix develop github:cyprienruffino/reNix-devtools`):

```sh
# For the PC, to try it with appload-run
cmake -B build-pc -G Ninja && cmake --build build-pc
cmake --install build-pc --prefix dist-pc/dice
appload-run dist-pc/dice

# For the tablet
cmake -B build-rm -G Ninja -DCMAKE_TOOLCHAIN_FILE=$RM_TOOLCHAIN_FILE && cmake --build build-rm
cmake --install build-rm --prefix dist/dice
rm-deploy dist/dice
```

The frontend is in `ui/` (QML); the backend, in `backend/` (C++), saves the
state and reads and writes the matches' files. The JSON is handled in QML.
