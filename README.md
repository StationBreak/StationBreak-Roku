# StationBreak for Roku

A port of [StationBreak](https://github.com/StationBreak/stationbreaktv) (live TV channels from a Jellyfin library)
to Roku. Work in progress.

- `CONVENTIONS.md`: the rules for every change. Read it first.
- `CLAUDE.md`: stack, commands, layout, and agent rules (`AGENTS.md` points there).
- `REFERENCE_COMMIT`: the reference repo commit this port follows.
- `docs/issues/`: the plan, one file per GitHub issue (#12 is the tracker).
- `docs/PORTING.md` and `prompts/`: how to run each issue with Aider.

## License

GPL-3.0-or-later with the StationBreak app-store additional permission, the same as the Fire TV app: see `LICENSE.md` and `NOTICE`.

## Testing

`npm test` compiles `src/` and runs the core tests headlessly with `@rokucommunity/brs`, which executes the compiled BrightScript in Node with no device.
The fnv1a64 vector check runs in Node, because the headless runner cannot read files outside the package.
