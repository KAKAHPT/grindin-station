# frozen_string_literal: true

require "test_helper"

# The new look (owner, 2026-12-12) dresses three groups of pages differently: an event's own pages (tournament and
# league), the circuit pages, and the lists. The group rides on <body data-look>; every other page gets none.
class PageLookHelperTest < ActionView::TestCase
  test "an event's own pages are the event look" do
    %w[/t/sevilla-cup /t/sevilla-cup/standings /t/sevilla-cup/metagame /leagues/abc /leagues/abc/standings/1]
      .each { |path| assert_equal "event", look_for(path), path }
  end

  test "circuit pages are the circuit look" do
    %w[/circuits /circuits/abc /circuits/abc/metagame].each { |path| assert_equal "circuit", look_for(path), path }
  end

  test "the lists are the list look" do
    %w[/events /tournaments /leagues /my-events /organizers /decks /rankings /o/cedh-pt]
      .each { |path| assert_equal "list", look_for(path), path }
  end

  test "any other page has no look of its own" do
    ["/", "/feed", "/metagame", "/p/kk", "/account", "/admin", "/organizer/tournaments/1", "/euro", "/eventsx",
     "/organizersx"].each { |path| assert_nil look_for(path), path }
  end

  private

  def look_for(path)
    request.path_info = path
    page_look
  end
end
