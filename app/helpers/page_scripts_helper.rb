# frozen_string_literal: true

module PageScriptsHelper
  # javascript_importmap_tags with the page's entry point as a file instead of a line written in the page. Moving from a
  # public page to Organizer mode without a reload, Turbo adds the new page's script: a written one carries a nonce the
  # policy of the page first opened does not know, so the browser refused it; the site's own files are always let in.
  def page_scripts(entry_point = "application")
    safe_join [
      tag.meta(name: "ask-back", content: t("common.ask_back")), # app/javascript/ask.js
      tag.meta(name: "choice-search", content: t("filters.search")), # app/javascript/choice_list.js
      tag.meta(name: "choice-none", content: t("common.choice_none")),
      javascript_inline_importmap_tag,
      javascript_importmap_module_preload_tags(entry_point: entry_point),
      tag.script(src: asset_path("#{entry_point}.js"), type: "module")
    ], "\n"
  end

  # /euro: its map is allowed by this page's own policy, which counts only when the browser loads it whole. Come to
  # from another page, Turbo is told to do that; between the page's own tabs it is not.
  def euro_opens_whole
    return if URI.parse(request.referer.to_s).path.to_s.end_with?("/euro")

    tag.meta(name: "turbo-visit-control", content: "reload")
  rescue URI::InvalidURIError
    nil
  end
end
