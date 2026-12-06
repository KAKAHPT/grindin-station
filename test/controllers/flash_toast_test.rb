# frozen_string_literal: true

require "test_helper"

# The toasts of the application layout (organizer, admin and account pages). Owner, 2026-12-06: a notice stayed too
# long over the tables and was a near-black box with a bright border; it leaves after two seconds and is a quiet grey.
class FlashToastTest < ActionDispatch::IntegrationTest
  test "a notice is a quiet grey toast that leaves after two seconds" do
    html = ApplicationController.render(partial: "application/notice", object: "Saved")
    toast = Nokogiri::HTML5.fragment(html).at_css("#flash-notice")

    assert_equal "flash", toast["data-controller"]
    assert_equal "2000", toast["data-flash-after-value"]
    classes = toast["class"].split
    assert_includes classes, "org-soft"
    assert_includes classes, "bg-surface"
    assert_includes classes, "border-line-strong"
    assert_not_includes classes, "border-accent/40"
    assert_includes toast.text, "Saved"
  end

  test "an alert is the same grey toast, marked in the danger colour, and stays until closed" do
    html = ApplicationController.render(partial: "application/alert", object: "Not saved")
    toast = Nokogiri::HTML5.fragment(html).at_css("#flash-alert")

    assert_nil toast["data-controller"]
    classes = toast["class"].split
    assert_includes classes, "org-soft"
    assert_includes classes, "bg-surface"
    assert_includes classes, "text-danger"
    assert_selector_in toast, "button[data-dismiss-target='#flash-alert']"
  end

  private

  def assert_selector_in(node, selector)
    assert node.at_css(selector), "expected #{selector}"
  end
end
