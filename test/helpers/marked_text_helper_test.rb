# frozen_string_literal: true

require "test_helper"

# Pins what organisers' league and event texts look like, so a Commonmarker
# upgrade that changes its defaults cannot change the pages silently.
class MarkedTextHelperTest < ActionView::TestCase
  include MarkedTextHelper

  test "a newline inside a paragraph stays a line break" do
    assert_equal "<p>Line one<br />\nline two</p>\n", marksmithed("Line one\nline two")
  end

  test "bare links become clickable" do
    assert_equal "<p>Visit <a href=\"https://cedhpt.com\">https://cedhpt.com</a> now</p>\n",
                 marksmithed("Visit https://cedhpt.com now")
  end

  test "strikethrough, bold and italics" do
    assert_equal "<p><del>old</del> <strong>bold</strong> <em>it</em></p>\n", marksmithed("~~old~~ **bold** _it_")
  end

  test "tables render as tables" do
    assert_includes marksmithed("| a | b |\n|---|---|\n| 1 | 2 |"), "<td>1</td>"
  end

  test "smart punctuation" do
    assert_equal "<p>“quotes” – dash</p>\n", marksmithed("\"quotes\" -- dash")
  end

  test "code blocks keep the language and get no colouring" do
    assert_equal "<pre lang=\"ruby\"><code>puts 1\n</code></pre>\n", marksmithed("```ruby\nputs 1\n```")
  end

  test "script tags never reach the page" do
    assert_not_includes marksmithed("<script>x</script> <strong>ok</strong>"), "<script"
  end
end
