# Godot project instructions

## Godot error handling

Use the connected godot-ai MCP tools for normal Godot work.

Keep the local Godot documentation out of context during normal work.

When a script or scene operation fails:

1. Read the actual Godot error, debugger output, or MCP response.
2. Make one focused correction.
3. Run the relevant validation again.
4. If the same issue still fails after three focused corrections, consult the local Godot 4.7 documentation.

Consult the local documentation immediately when:

- the error says a class, method, property, signal, enum, or parameter does not exist;
- the code may depend on a Godot version-specific API;
- the available MCP metadata conflicts with remembered Godot syntax.

The local documentation corpus is:

E:\Godot\godot-4.7-codex-docs-skill

When consulting it:

- search by the exact class, method, property, or signal name;
- use CATALOG.md for workflows and concepts;
- read only the matching gdd_*.md page or one member block;
- do not load the whole repository, the ZIP file, or all of CATALOG.md;
- quote the actual Godot 4.7 signature before changing the code.

After consulting the documentation, apply the smallest correction and validate it through godot-ai.
