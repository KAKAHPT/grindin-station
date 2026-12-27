# frozen_string_literal: true

require "application_system_test_case"

# The organizer's public page, the owner's design of 2026-12-27: the banner whole on top from side to side, with nothing
# written over it; the picture on its foot, the whole name, the figures in words, the links and Follow; circuits as one
# line each and the phone's events with their whole names.
class OrganizerPageLookTest < ApplicationSystemTestCase
  WIDTHS = [360, 390, 640, 768, 1024, 1280, 1440, 1920].freeze
  LOCALES = %w[en pt es].freeze

  LOOK = <<~JS
    (() => {
      const all = (key) => [...document.querySelectorAll(key)].filter((el) => el.offsetParent);
      const box = (el) => el.getBoundingClientRect();
      const head = document.querySelector("[data-organizer-header]"), h1 = head.querySelector("h1");
      const cover = head.querySelector(".og-cover"), bar = box(document.querySelector("[data-topbar]"));
      const words = all("[data-organizer-header] :is(h1, p, a, button)").map(box);
      const parts = [h1, ...all("[data-organizer-who], [data-organizer-actions], [data-organizer-more]")].map(box);
      const hit = (a, b) => a.left < b.right - 0.5 && b.left < a.right - 0.5 && a.top < b.bottom - 0.5 && b.top < a.bottom - 0.5;
      const wordsWhole = (el) => el.textContent.trim().split(/\s+/).every((word) => {
        const text = document.createTreeWalker(el, NodeFilter.SHOW_TEXT).nextNode(), at = text.data.indexOf(word), range = document.createRange();
        range.setStart(text, at); range.setEnd(text, at + word.length);
        return new Set([...range.getClientRects()].map((r) => Math.round(r.top))).size === 1;
      });
      return {
        nameWhole: h1.scrollWidth <= h1.clientWidth + 1 && getComputedStyle(h1).textOverflow !== "ellipsis",
        inside: words.every((b) => b.left >= 0 && b.right <= innerWidth + 0.5),
        apart: parts.every((a, i) => parts.every((b, j) => i >= j || !hit(a, b))),
        coverWide: !cover || (box(cover).left <= 0 && box(cover).right >= document.documentElement.clientWidth),
        coverTop: !cover || Math.abs(box(cover).top - bar.bottom) < 1.5,
        coverClear: !cover || words.every((b) => b.top >= box(cover).bottom - 8),
        rows: all(".org-ev-text b").every((el) => el.scrollWidth <= el.clientWidth + 1),
        towns: all("[data-ticket-city] .truncate").every((el) => el.scrollWidth <= el.clientWidth + 1),
        words: [h1, ...all(".cc-line .cc-name")].every(wordsWhole),
        still: document.documentElement.scrollWidth <= document.documentElement.clientWidth,
      };
    })()
  JS

  setup do
    @user = User.create!(name: "Weatherlight Games Collectibles", password: "password123",
                         handle: "weatherlight-games-shop", email_address: "org-#{SecureRandom.hex(3)}@example.com")
    links = { "website" => "https://example.com", "instagram" => "https://instagram.com/x",
              "youtube" => "https://youtube.com/@x", "discord" => "https://discord.gg/grindin",
              "twitch" => "https://twitch.tv/x", "x" => "https://x.com/x" }
    @organizer = EventOrganizer.create!(user: @user, description: "Monthly leagues.", links: links,
                                        location: "Vila Nova de Gaia, Portugal")
    @circuit = Circuit.create!(name: "cEDH PT Nationals 2027", event_organizer: @organizer)
    @bare = Circuit.create!(name: "Norte Series", event_organizer: @organizer)
    TournamentBuilder.build(players: 2, organizer: @organizer, state: :registration_open)
      .update!(name: "cEDH PT Nationals 2027 – Weatherlight Games & Collectibles #1", circuit: @circuit,
               address: "Rua Direita 1, Vila Nova de Famalicão")
    TournamentBuilder.build(players: 2, organizer: @organizer, state: :registration_open)
      .update!(name: "Closed Cup", state: :registration_closed, address: "Rua Direita 1, Vila Nova de Famalicão")
  end

  test "nothing is cut, covered or over the banner at any width, in every language, with and without a banner" do
    [false, true].each do |banner|
      attach_banner if banner
      WIDTHS.each do |width|
        screen(width)
        LOCALES.each do |locale|
          visit organizer_profile_path(@user.handle, locale: locale)
          assert_selector "[data-organizer-header] h1"
          assert_selector ".og-cover img", visible: :all if banner
          look = page.evaluate_script(LOOK)
          assert look.values.all?, "#{width} px, #{locale}, banner #{banner}: #{look.reject { |_, ok| ok }.keys}"
        end
      end
    end
  end

  test "a circuit is one line on a computer, its picture beside the words, and the whole line opens it" do
    screen(1280)
    visit organizer_profile_path(@user.handle)
    card = page.evaluate_script(<<~JS)
      (() => {
        const box = (key) => document.querySelector(`[data-organizer-circuits] ${key}`).getBoundingClientRect();
        const card = box(".circuit-card"), cover = box(".cc-cov"), name = box(".cc-name");
        return { wide: card.width > 1100, beside: name.left >= cover.right, low: card.height < 150 };
      })()
    JS
    assert card.values.all?, card.to_s
    # Without events the words stay beside the picture, one under the other as in every line.
    bare = page.evaluate_script(<<~JS)
      (() => {
        const box = (key) => document.querySelector(`[data-organizer-circuits] [data-circuit="#{@bare.id}"] ${key}`).getBoundingClientRect();
        const cover = box(".cc-cov"), name = box(".cc-name");
        return { beside: name.left >= cover.right, middle: Math.abs((name.top + name.bottom) / 2 - (cover.top + cover.bottom) / 2) < 6 };
      })()
    JS
    assert bare.values.all?, bare.to_s
    find("[data-organizer-circuits] [data-circuit='#{@circuit.id}']").click
    assert_current_path circuit_path(@circuit)
  end

  test "Follow is a white button" do
    visit organizer_profile_path(@user.handle)
    follow = find("[data-organizer-actions] [data-follow]")
    assert_equal "rgb(238, 240, 242)", follow.evaluate_script("getComputedStyle(this).backgroundColor")
  end

  private

  def attach_banner
    @organizer.banner.attach(io: file_fixture("cover1.jpg").open, filename: "b.jpg", content_type: "image/jpeg")
  end

  def screen(width)
    return use_phone_viewport(width: width) if width < 640

    page.driver.browser.execute_cdp("Emulation.setDeviceMetricsOverride",
                                    width: width, height: 900, deviceScaleFactor: 1, mobile: false)
  end
end
