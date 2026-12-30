# springline.fun

The website: two pages and one for wrong addresses. Nothing is built, and nothing is loaded from elsewhere.

```sh
python3 -m http.server 8000 --bind 127.0.0.1 --directory site/public
```

shows it at <http://127.0.0.1:8000>, but without what `public/_headers` adds and without the short address `/how`.

| | |
| --- | --- |
| `public/index.html` | The first page. Each part of it has its own file in `styles/` and `scripts/` |
| `public/scripts/springs.js` | The springs that nearly everything moves on |
| `public/scripts/looks/` | The panel in its four looks, drawn after the real one |
| `public/how.html` | How it was made |
| `wrangler.jsonc`, `worker.js` | How Cloudflare serves it. `worker.js` only cuts out the part of the film that a browser asks for |
| `www/` | Leads from www.springline.fun to springline.fun |

The film isn't in the repository, because everyone would download its 17 MB with the code. It is at
<https://springline.fun/film/springline.mp4> and belongs in `public/film/`.

Whoever looks after the site puts it online with `npx wrangler deploy` in `site/`, and the same in `site/www/` when that
changes. All numbers on the pages are made up, except those under "So light you'll forget it's there". Below them stands
how they were measured.
