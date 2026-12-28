# Conformance

What every server package says, in one place. The Elixir package (`elixir/`)
and the Ruby package (`ruby/`) each read these files in their own tests, so a
change to one that the other does not make fails there.

- `shell.json`: user agents, and what each says of the app and its build; the
  values a server may send in `X-Shell-Present` and `X-Shell-Minimum-Build`.
- `markup.json`: each declaration a package writes, and the attributes its
  element must carry. A bare attribute and an empty one are the same
  (`data-shell-tabs` and `data-shell-tabs=""`), and both are written `""` here.
- `probe.json`: what the probe's endpoint answers.

A new server package reads the same files. A change here is a change to the
protocol: `docs/protocol.md` says it first.
