# Grindin Station

Tournament software for competitive Commander (cEDH) and other multiplayer games: Swiss rounds at tables of four with
fair seats, top cuts, leagues and circuits, live on every phone.

https://grindinstation.gg

Built on [Canivete](https://github.com/fbatista/canivete) by Fábio Batista.

## Running it

You need [mise](https://mise.jdx.dev) and PostgreSQL 17 with PostGIS on `127.0.0.1:5432` (user and password
`postgres`).

```bash
mise install
[ -f .env ] || printf 'DB_HOST=127.0.0.1\n' > .env
mise exec -- npm ci
mise exec -- bin/setup --skip-server
mise exec -- bin/dev
```

## Tests

```bash
mise exec -- bin/rails test
mise exec -- bin/rails test:system
mise exec -- bin/rubocop
```

`bin/rails "grindin:simulate[2000]"` measures how fairly the seats are shared out and fails if that gets worse.

## License

MIT, see [LICENSE](LICENSE). Credits are in [CREDITS.md](CREDITS.md).
