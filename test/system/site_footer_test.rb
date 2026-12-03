# frozen_string_literal: true

require "application_system_test_case"

# On a page shorter than the screen the site footer sits at the bottom, with no empty band under it.
class SiteFooterTest < ApplicationSystemTestCase
  teardown { page.driver.browser.manage.window.resize_to(1280, 960) } # back to the size the other tests expect

  test "a short page keeps the footer at the bottom of the screen" do
    page.driver.browser.manage.window.resize_to(1280, 1800) # a tall desktop screen: the empty list is shorter
    visit organizers_path(q: "nobody-by-this-name")
    assert_selector "footer[data-site-footer]"

    footer_bottom = page.evaluate_script(
      "document.querySelector('footer[data-site-footer]').getBoundingClientRect().bottom + window.scrollY"
    )
    assert_in_delta page.evaluate_script("window.innerHeight"), footer_bottom, 1
  end
end
