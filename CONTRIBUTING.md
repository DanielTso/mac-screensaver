# Contributing to mac-screensaver

Thanks for taking the time to contribute!

## Development setup

- **Linux / WSL:** the simulation (`DriftCore`) is plain Swift + Foundation. Run its tests with Docker:
  `docker run --rm -v "$PWD:/src" -w /src swift:6.0 swift test`
- **macOS:** building the screensaver needs Apple's SDK. Install the Command Line Tools (`xcode-select --install`), then run `scripts/build.sh` and `scripts/smoke-test.sh`.
- **CI is the source of truth** for the Mac build. Every push and pull request is built, verified and smoke-tested on a GitHub Actions macOS runner, and the resulting `Drift-saver` artifact is what users install.

## Workflow

1. Fork the repository and create a topic branch from `main`.
2. Make your change, with tests where it makes sense.
3. Make sure the project's checks pass.
4. Open a pull request describing *what* changed and *why*.

## Commit messages

Use short, imperative subject lines (`Add retry to client`, not `Added retries`).
Reference issues in the body where relevant. We recommend
[Conventional Commits](https://www.conventionalcommits.org/) so the changelog is easy to maintain.

## Reporting bugs

Open an issue using the bug report template and include steps to reproduce.
