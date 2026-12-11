# frozen_string_literal: true

require "application_system_test_case"

# Owner on staging, 2026-12-11: on the Euro pages a switch, a filter or a Save must leave the page where it was;
# By country · By country TO on Eurostaff's Tickets sent it back to the top.
class EuroKeepPlaceTest < ApplicationSystemTestCase
  include EuroTickets

  setup do
    euro_final_to(users(:player_one))
    @spain = euro_country_to(users(:player_two), country: "ES")
    euro_country_to(users(:player_four), country: "PT")
    euro_seats(400)
    %w[ES PT IT FR DE GB NL PL].each { |country| euro_pool(country, 20) }
    euro_accepted(@spain, tickets: 6)
  end

  test "By country and By country TO keep the Tickets page where it was" do
    staff_page eurostaff_tickets_path
    before = scroll_to("[data-euro-ticket-views]")
    find("[data-euro-ticket-views] a", text: "By country TO").click
    assert_current_path(/by=to/)
    assert_stays_near before

    find("[data-euro-ticket-views] a", text: "By country", exact_text: true).click
    assert_no_current_path(/by=to/)
    assert_stays_near before
  end

  test "saving a country's tickets keeps the Tickets page where it was" do
    staff_page eurostaff_tickets_path
    before = scroll_to("tr[data-euro-pool='PT']")
    within("tr[data-euro-pool='PT']") do
      fill_in "pool[tickets]", with: "25"
      click_button "Save"
    end
    assert_selector "tr[data-euro-pool='PT'] input[value='25']"
    assert_stays_near before
  end

  test "the filter of Eurostaff's Qualified players keeps the page where it was" do
    staff_page eurostaff_qualified_path
    before = scroll_to("[data-euro-qualified-search]")
    within("[data-euro-qualified-search]") { find("[type=submit]").click }
    assert_current_path(/qualified\?/)
    assert_stays_near before
  end

  test "a filter of the public page keeps it where it was" do
    use_phone_viewport(width: 390, height: 420)
    visit euro_path
    before = scroll_to("[data-euro-filters]")
    first("[data-euro-filters] select").execute_script(
      "this.value = 'ES'; this.dispatchEvent(new Event('change', { bubbles: true }))"
    )
    assert_current_path(/country=ES/)
    assert_stays_near before
  end

  test "a switch of Admin Euro's permissions keeps the page where it was" do
    sign_in_as users(:admin_user)
    use_phone_viewport(width: 390, height: 420)
    visit admin_euro_permissions_path
    row = "tr[data-permission='final_to_edits_page']"
    before = scroll_to(row)
    was = find(row)["data-on"]
    find("#{row} [type=submit]").click
    assert_selector "#{row}:not([data-on='#{was}'])"
    assert_stays_near before
  end

  test "a form refused with its errors is shown from the errors, not from where the button was" do
    staff_page eurostaff_page_path
    { "starts_on" => "2028-06-03", "ends_on" => "2028-06-01" }.each do |field, day|
      page.execute_script("document.querySelector(\"[name='championship[#{field}]']\").value = '#{day}'")
    end
    before = scroll_to("form[data-euro-page-form] [type=submit]")
    find("form[data-euro-page-form] [type=submit]").click
    assert_selector "[data-page-errors]"
    page.document.synchronize(3) do
      now = page.evaluate_script("window.scrollY")
      raise Capybara::ExpectationNotMet, "still at #{now}" unless now < before - 200
    end
  end

  private

  def staff_page(path)
    sign_in_as users(:player_one)
    use_phone_viewport(width: 390, height: 420)
    visit path
  end

  def scroll_to(selector)
    page.execute_script("window.scrollTo(0, 0); window.scrollBy(0, document.querySelector(#{selector.to_json})" \
                        ".getBoundingClientRect().top - 64)")
    scrolled = page.evaluate_script("window.scrollY")
    assert_operator scrolled, :>, 40, "the page is scrolled down"
    scrolled
  end

  def assert_stays_near(before)
    page.document.synchronize(3) do
      now = page.evaluate_script("window.scrollY")
      raise Capybara::ExpectationNotMet, "scrolled to #{now}, was #{before}" unless (now - before).abs <= 30
    end
  end
end
