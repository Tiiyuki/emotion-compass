# Visual checks

Run the A02/A04/A05/A06 browser checks and refresh the ignored screenshots with:

```bash
docker compose exec -e RAILS_ENV=test -e CHROME_BIN=/usr/bin/chromium web bundle exec rspec spec/visual_checks/visual_checks.rb
```

Screenshots are written to `tmp/screenshots/visual_checks/`, which is ignored by Git. The spec is intentionally named `visual_checks.rb` rather than `*_spec.rb`, so it does not add screenshot work to the default RSpec suite. It uses only the test database and example email addresses; it does not send mail.
