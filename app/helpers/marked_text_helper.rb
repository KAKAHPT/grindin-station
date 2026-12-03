# frozen_string_literal: true

module MarkedTextHelper
  include ActionView::Helpers::SanitizeHelper

  # Commonmarker 3 renders plain CommonMark unless told otherwise; these are the
  # 2.x defaults the league and event texts were written against (line breaks,
  # bare links, strikethrough, tables, task lists). No syntax highlighting.
  MARKDOWN = Commonmarker.new(options: {
    parse: { smart: true },
    render: { hardbreaks: true, github_pre_lang: true, escaped_char_spans: true },
    extension: { strikethrough: true, table: true, autolink: true, tasklist: true, shortcodes: true, header_ids: "" }
  }, plugins: {})

  def marksmithed(text)
    return if text.blank?

    sanitized = sanitize(text, tags: %w[strong em a code pre])
    MARKDOWN.to_html(sanitized).html_safe # rubocop:disable Rails/OutputSafety
  end
end
