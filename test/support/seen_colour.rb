# frozen_string_literal: true

# System tests: the colour the eye sees behind an element, its own background laid over every ancestor's down to the
# first solid one, as the sum of red, green and blue (white is 765).
module SeenColour
  SEEN = <<~JS
    (selector) => {
      const parse = (c) => {
        const n = c.match(/[\\d.]+/g).map(Number);
        const rgb = c.startsWith("color(") ? n.slice(0, 3).map((v) => v * 255) : n.slice(0, 3);
        return [...rgb, n.length > 3 ? n[3] : 1];
      };
      const layers = [];
      for (let el = document.querySelector(selector); el; el = el.parentElement) {
        const layer = parse(getComputedStyle(el).backgroundColor);
        if (layer[3] > 0) layers.push(layer);
        if (layer[3] >= 1) break;
      }
      let seen = [0, 0, 0];
      layers.reverse().forEach(([r, g, b, a]) => { seen = [r, g, b].map((v, i) => v * a + seen[i] * (1 - a)); });
      return Math.round(seen.reduce((sum, v) => sum + v));
    }
  JS

  def seen(selector)
    page.evaluate_script("(#{SEEN})(#{selector.to_json})")
  end
end
