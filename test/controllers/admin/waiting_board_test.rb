# frozen_string_literal: true

require "test_helper"

module Admin
  # Owner, 2026-12-11 (option B): the admin Overview opens with what waits for a site admin's answer, one line per
  # kind with who waits, since when and a Review button; only kinds with something waiting are listed.
  class WaitingBoardTest < ActionDispatch::IntegrationTest
    include EuroCircuit

    setup { euro_sign_in users(:admin_user) }

    def judge_request(user, created_at: Time.current)
      JudgeRequest.create!(user: user, kind: "community", reference: "Ana, ana@x.pt", experience: "x" * 40,
                           country: "PT", languages: "Português", accepted_conduct: true, created_at: created_at)
    end

    test "with nothing waiting the board says so, above the numbers" do
      get admin_root_path

      assert_select "[data-admin-waiting] [data-waiting-none]"
      assert_select "[data-admin-waiting] [data-waiting-row]", count: 0
      assert_select "[data-admin-waiting] ~ [data-now]"
    end

    test "organizer requests: how many, who, since when, and Review opens the list" do
      WaitlistSignup.create!(name: "Loja do Rui", email: "rui@example.com", created_at: 4.days.ago)
      WaitlistSignup.create!(name: "Ana Events", email: "ana@example.com")
      WaitlistSignup.create!(name: "Old", email: "old@example.com", declined_at: Time.current)
      get admin_root_path

      assert_select "[data-waiting-row='organizers']" do
        assert_select "[data-waiting-count]", text: "2"
        assert_select "[data-waiting-names]", text: /Loja do Rui, Ana Events/
        assert_select "[data-waiting-since]", text: /4 days/
        assert_select "a[data-waiting-review][href='#{admin_organizers_path}']"
      end
      # The total is in the head of the page, once (owner, 2026-12-24).
      assert_select "[data-admin-head] [data-head-waiting]", text: "2 requests waiting for you"
      assert_select "[data-admin-waiting] h2", text: "Waiting for you"
    end

    test "judge requests name the people; past three names the rest is counted" do
      %i[player_one player_two player_three player_four].each_with_index do |name, index|
        judge_request(users(name), created_at: (index + 1).hours.ago)
      end
      get admin_root_path

      assert_select "[data-waiting-row='judges']" do
        assert_select "[data-waiting-count]", text: "4"
        assert_select "[data-waiting-names]", text: /#{users(:player_four).name}.*and 1 more/m
        assert_select "[data-waiting-since]", text: /today/i
        assert_select "a[data-waiting-review][href='#{admin_judges_path}']"
      end
    end

    test "events that ask to be featured and reported posts" do
      event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer))
      event.update_columns(featured_requested: true, featured: false) # rubocop:disable Rails/SkipsModelValidations
      post = Post.create!(user: users(:player_one), kind: "thought", body: "Great weekend")
      post.update_columns(reports_count: 2) # rubocop:disable Rails/SkipsModelValidations
      get admin_root_path

      assert_select "[data-waiting-row='featured']" do
        assert_select "[data-waiting-names]", text: /#{event.name}/
        assert_select "a[data-waiting-review][href='#{admin_events_path(featured: 'requested')}']"
      end
      assert_select "[data-waiting-row='posts'] a[data-waiting-review][href='#{admin_feed_path}']"
    end

    test "the European Championship's waiting steps are one line to Admin Euro" do
      role = euro_regional_to(users(:player_three), parent: euro_country_to(users(:player_two)))
      ::Euro::Event.create!(event: euro_tournament(role), role: role, country: role.country, tickets_asked: 4,
                            tickets: 0, state: "with_country", state_since: 2.days.ago)
      get admin_root_path

      assert_select "[data-waiting-row='euro']" do
        assert_select "[data-waiting-count]", text: "1"
        assert_select "a[data-waiting-review][href='#{admin_euro_root_path}']"
      end
    end

    test "news articles a TO sent for approval are one line to Eurostaff's News" do
      ::Euro::Article.create!(title: "Spain opens", body: "Text.", author: users(:player_two), state: "pending",
                              submitted_at: 3.days.ago)
      ::Euro::Article.create!(title: "A draft", body: "Text.", author: users(:player_two))
      get admin_root_path

      assert_select "[data-waiting-row='euro_articles']" do
        assert_select "[data-waiting-count]", text: "1"
        assert_select "[data-waiting-names]", text: /Spain opens/
        assert_select "a[data-waiting-review][href='#{eurostaff_articles_path}']"
      end
    end

    test "a paused module's line is left out" do
      post = Post.create!(user: users(:player_one), kind: "thought", body: "Great weekend")
      post.update_columns(reports_count: 2) # rubocop:disable Rails/SkipsModelValidations
      Features.switch!(:feed, false)
      get admin_root_path

      assert_select "[data-waiting-row='posts']", count: 0
    end
  end
end
