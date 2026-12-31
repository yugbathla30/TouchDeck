// Sends the visitor to the disk image of the newest release, so the site never needs an edit
// when a new version is published. If GitHub does not answer, the last known one is used.
const REPO = "yugbathla30/TouchDeck";
const FALLBACK = `https://github.com/${REPO}/releases/download/v1.0.0/TouchDeck-1.0.0.dmg`;

module.exports = async (request, response) => {
  let target = FALLBACK, fresh = false;
  try {
    const answer = await fetch(`https://api.github.com/repos/${REPO}/releases/latest`, {
      headers: { accept: "application/vnd.github+json", "user-agent": "touchdeck-website" },
      signal: AbortSignal.timeout(3000),
    });
    const image = answer.ok && (await answer.json()).assets.find((asset) => asset.name.endsWith(".dmg"));
    if (image) { target = image.browser_download_url; fresh = true; }
  } catch {}
  response.setHeader("cache-control", `public, max-age=0, s-maxage=${fresh ? 900 : 60}`);
  response.setHeader("x-robots-tag", "noindex");
  response.redirect(307, target);
};
