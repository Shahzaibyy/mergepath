# Kingtile website (GitHub Pages)

Static site served from this `gh-pages` branch at https://shahzaibyy.github.io/mergepath/

- `index.html`: app home page
- `privacy/index.html`: privacy policy (the URL used in Google Play Console)
- `404.html`, `sitemap.xml`, `assets/`

No build step: `.nojekyll` makes GitHub Pages serve the files as they are.
When the app's data practices change (new SDK, new permission), update
`privacy/index.html` and its "Last updated" date before releasing.
