# frozen_string_literal: true

require "application_system_test_case"

# On a phone a page never slides sideways: even if something on it is wider than the screen, the page clips it
# instead of letting the reader drag the whole page off to one side.
class NoSidewaysDragTest < ApplicationSystemTestCase
  test "a page wider than the phone does not scroll sideways" do
    use_phone_viewport
    visit root_path

    page.execute_script(<<~JS)
      const wide = document.createElement("div");
      wide.style.width = "900px";
      wide.style.height = "10px";
      document.querySelector("main").appendChild(wide);
      window.scrollTo(400, 0);
    JS

    assert_equal 0, page.evaluate_script("window.scrollX")
    assert_equal page.evaluate_script("document.documentElement.clientWidth"),
                 page.evaluate_script("document.documentElement.scrollWidth")
  end
end
