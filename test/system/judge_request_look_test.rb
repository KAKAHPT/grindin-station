# frozen_string_literal: true

require "application_system_test_case"

# The judge request in the new look (the form where people ask to be a judge must wear
# the new colours and layout too). The form is a page like the account (no pop-up frame with an empty band around
# it), the same with its errors; the account's Judge card says where the request stands in a coloured word: waiting
# in amber, not approved in red, a judge's verified date in green.
class JudgeRequestLookTest < ApplicationSystemTestCase
  AMBER = "rgb(251, 191, 36)"
  GREEN = "rgb(111, 211, 154)"
  RED = "rgb(248, 113, 113)"
  SIZES = [nil, [390, 844], [360, 780]].freeze
  PAGE = <<~JS
    (() => {
      const title = document.querySelector("[data-account] h1").getBoundingClientRect();
      const card = document.querySelector("[data-account] .judge-form").getBoundingClientRect();
      return {
        frames: document.querySelectorAll("[data-modal-card]").length,
        aligned: Math.abs(title.left - card.left) < 2,
        sideways: document.documentElement.scrollWidth > window.innerWidth
      };
    })()
  JS

  setup do
    @user = User.create!(name: "Rui Pedido", handle: "rui-pedido", email_address: "rui-pedido@example.com",
                         password: "password123", country: "PT")
    sign_in_as(@user)
  end

  test "the request form is a page like the account, on a computer and on phones" do
    SIZES.each do |size|
      use_phone_viewport(width: size[0], height: size[1]) if size
      where = size ? "#{size[0]} px" : "computer"
      visit new_judge_request_path
      look = page.evaluate_script(PAGE)
      assert_equal 0, look["frames"], "no pop-up frame around the form (#{where})"
      assert look["aligned"], "the title over the form's card, like the account (#{where})"
      assert_not look["sideways"], "no sideways scroll (#{where})"
    end
  end

  test "a refused request comes back in the same page with its errors" do
    visit new_judge_request_path
    page.execute_script("document.querySelectorAll('.judge-form [required], .judge-form [minlength]')" \
                        ".forEach((el) => { el.removeAttribute('required'); el.removeAttribute('minlength'); })")
    find("[data-form-footer] button").click
    assert_selector ".judge-form [role=alert]"
    assert_equal 0, page.evaluate_script(PAGE)["frames"]
  end

  test "the account card says where the request stands in a coloured word" do
    request = JudgeRequest.create!(user: @user, kind: "community", reference: "Fábio, cEDH PT", country: "PT",
                                   experience: "Judged twenty cEDH events in Lisbon.", accepted_conduct: true)
    visit account_path(section: "judge")
    assert_equal AMBER, state_colour("[data-judge-state-word=pending]")

    request.update!(declined_at: Time.current, decline_reason: "No reference.")
    visit account_path(section: "judge")
    assert_equal RED, state_colour("[data-judge-state-word=declined]")

    @user.update!(judge_since: Time.current, judge_kind: "community", judge_verified_at: Time.current)
    visit account_path(section: "judge")
    assert_equal GREEN, state_colour("[data-judge-state-word=judge]")
  end

  private

  def state_colour(selector)
    page.evaluate_script("getComputedStyle(document.querySelector(#{selector.to_json})).color")
  end
end
