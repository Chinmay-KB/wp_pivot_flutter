---
layout: default
title: Home
---

<section class="hero-sheet" aria-labelledby="home-title">
  <div class="hero-copy">
    <h1 id="home-title"><span class="title-line">Rebuilding the</span><span class="title-line">Windows Phone UI</span><span class="title-line">in Flutter.</span></h1>
    <p class="lead">This project records Windows Phone behavior, publishes the evidence, and rebuilds supported interactions in Flutter.</p>
  </div>
  <article class="study-feature" aria-labelledby="study-title">
    <h2 id="study-title">Pivot, recorded and compared.</h2>
    <p class="study-summary">The first published study records Microsoft’s Pivot control and compares it with the Flutter implementation. It reports differences instead of claiming a perfect match.</p>
    <a class="primary-link" href="{{ '/research/pivot/' | relative_url }}">Read the published study <span aria-hidden="true">→</span></a>
  </article>
</section>

<section class="research-index" aria-labelledby="index-title">
  <h2 id="index-title">Research index</h2>
  <div class="index-grid">
    <a class="index-link" href="{{ site.github_repo }}"><strong>Package</strong><span>WpPivotView and six opt-in controls, v2.4.0.</span></a>
    <a class="index-link" href="{{ '/captures/' | relative_url }}"><strong>Captures</strong><span>Pivot, Start screen (23 IDs / 20 clips), and 17 micro-control emulator trials.</span></a>
    <a class="index-link" href="{{ '/research/start-screen/' | relative_url }}"><strong>Newest study</strong><span>Start-screen and app-list primitive evidence from the WP8.1 emulator.</span></a>
    <a class="index-link" href="{{ '/research/components/micro-controls/' | relative_url }}"><strong>Micro controls</strong><span>Slider, ProgressBar, and TiltEffect measurements.</span></a>
    <a class="index-link" href="{{ '/demo/' | relative_url }}"><strong>Try them live</strong><span>The component gallery running as a Flutter web app.</span></a>
    <a class="index-link" href="{{ '/resources/' | relative_url }}"><strong>Sources</strong><span>Archived Microsoft documents and references.</span></a>
  </div>
</section>
