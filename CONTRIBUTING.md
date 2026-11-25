# Contributing

Contributions are welcome: bug reports, fixes, translations, new apps and integrations.

## AI assistance

Using AI tools to write code is fine. The engineer who opens the pull request is the one who owns it: you must understand every line you submit, be able to explain the technical reasoning behind the change, and have tested it yourself. A pull request is judged on the solution, not on how it was written.

## Before you open a pull request

1. Run the test suite and make sure it passes:

   ```bash
   for t in tests/*_test.lua; do lua "$t" addon; done
   ```

2. The pull request also runs [GLuaTest](https://github.com/CFC-Servers/GLuaTest) in a real Garry's Mod server (the framework behind CFC's `gmod_tests`). Those tests live in `lua/tests/ifruit/` and cover loading, languages and the server API. Add a case there when you add server behavior.
3. Test the change in game when it touches client code (drawing, input, the hand, the camera). The headless tests use stubs, so they cannot prove that client code works in the real engine. Say in the pull request what you tested and what you could not.
4. If you changed or added a setting, regenerate the operator guide:

   ```bash
   lua tests/gen_operator_docs.lua addon > docs/OPERATORS.md
   ```

5. If you changed the API, update `docs/API.md` and the example in `examples/ifruit_example`.

## Style

- One function does one thing. If it does more, split it.
- camelCase for variables and functions, PascalCase for tables that act as classes or modules.
- Keep statements grouped by purpose and separate the groups with a blank line.
- Comments only where the code cannot say it. Public functions use LuaLS doc annotations.
- Player facing text goes through `DuckIFruit.L` and needs a key in every file under `addon/lua/duck_ifruit/shared/lang/`. `tests/lang_test.lua` checks it.
- Anything that stores data about players must be added to the catalog in `utilities/shared/sh_admin.lua` so operators can see it.

## Translations

Copy `addon/lua/duck_ifruit/shared/lang/en.lua` to a new file, translate the values, add the code to `Lang.Codes` in `shared/sh_lang.lua` and to the loader manifest in `addon/lua/autorun/duck_ifruit_init.lua`. Keep the `%s` and `%d` placeholders.

## Commits

Use conventional commits with a scope, for example `fix(camera): keep the zoom after switching to selfie`.
