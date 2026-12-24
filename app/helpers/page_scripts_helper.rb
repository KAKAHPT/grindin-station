# frozen_string_literal: true

module PageScriptsHelper
  # javascript_importmap_tags with the page's entry point as a file instead of a line written in the page. Moving from a
  # public page to Organizer mode without a reload, Turbo adds the new page's script: a written one carries a nonce the
  # policy of the page first opened does not know, so the browser refused it; the site's own files are always let in.
  def page_scripts(entry_point = "application")
    safe_join [
      javascript_inline_importmap_tag,
      javascript_importmap_module_preload_tags(entry_point: entry_point),
      tag.script(src: asset_path("#{entry_point}.js"), type: "module")
    ], "\n"
  end
end
