# frozen_string_literal: true

require "application_system_test_case"

# Owner on a phone, 2026-12-13: between a ticket's cover and its lower part a line showed, with lights under it. The
# lists' tickets are see-through glass (owner's pick, 2026-12-12) and the cover ended in a solid colour, so the page's
# card mosaic showed under the cover's edge. The cover's picture and shade now fade out to nothing at the bottom, so
# the ticket's own ground runs on under the cover, and the cover's light edge melts into the ticket's, with a real
# cover and with the automatic banner.
class TicketCoverSeamTest < ApplicationSystemTestCase
  LOOK = <<~JS
    ((sel) => { const t = document.querySelector(sel), cov = t.querySelector(".lp-evr-cov");
                const pic = getComputedStyle(cov.querySelector(".lp-evr-ban, .lp-evr-auto"));
                const mask = pic.maskImage !== "none" ? pic.maskImage : pic.webkitMaskImage;
                const last = (img) => (img.match(/rgba?\\([^)]*\\)|transparent/g) || [img]).pop();
                const rim = getComputedStyle(cov, "::after");
                return [last(mask), last(getComputedStyle(cov.querySelector(".lp-evr-shade")).backgroundImage),
                        last(rim.maskImage !== "none" ? rim.maskImage : rim.webkitMaskImage)]; })(arguments[0])
  JS

  test "the cover fades out at its bottom, so nothing marks the edge to the lower part" do
    covered = events(:medium_tournament)
    covered.cover.attach(io: Rails.root.join("db/euro_defaults/banner.jpg").open, filename: "banner.jpg")
    plain = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                    state: :registration_open)
    visit events_path
    [covered, plain].each do |event|
      ticket = "[data-upcoming-event='#{event.slug}']"
      assert_selector "#{ticket} .lp-evr-cov"
      mask_end, shade_end, rim_end = page.evaluate_script(LOOK, ticket)
      assert_includes ["transparent", "rgba(0, 0, 0, 0)"], mask_end, "#{event.name}: the picture fades out"
      assert_match(/rgba\(\d+, \d+, \d+, 0\)/, shade_end, "#{event.name}: the shade fades out")
      assert_includes ["transparent", "rgba(0, 0, 0, 0)"], rim_end, "#{event.name}: the cover's light edge fades out"
    end
  end
end
