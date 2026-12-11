# frozen_string_literal: true

require "test_helper"

module Euro
  class QualifiedPageTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
    include EuroTickets

    TABS = %w[overview qualified metagame organizers].freeze

    setup do
      euro_final_to(users(:player_one))
      @spain = euro_country_to(users(:player_two), country: "ES")
      @portugal = euro_country_to(users(:player_four), country: "PT")
      euro_seats(100)
      euro_pool("ES", 30)
      euro_pool("PT", 10)
      @madrid = euro_finished(@spain, tickets: 4)
      @madrid.event.update_columns(name: "Madrid Open") # rubocop:disable Rails/SkipsModelValidations
      @lisboa = euro_finished(@portugal, tickets: 2)
      @lisboa.event.update_columns(name: "Lisboa Invitational") # rubocop:disable Rails/SkipsModelValidations
      @first = euro_qualified(@madrid, :player_two, place: 1)
      @second = euro_qualified(@madrid, :player_two, place: 2)
      @third = euro_qualified(@lisboa, :player_four, place: 1)
    end

    def commander(ticket, text)
      ticket.event_participant.update_columns(commander: text) # rubocop:disable Rails/SkipsModelValidations
    end

    def profile(ticket, visibility)
      ticket.player.user.tap { |user| user.update_columns(visibility: visibility) } # rubocop:disable Rails/SkipsModelValidations
    end

    test "the Qualified players tab lists the approved tickets with the event, the place and the country" do
      waiting = euro_give(@madrid, :player_two, euro_placed(@madrid)[2]).first
      get euro_path(tab: "qualified")

      assert_response :success
      assert_select "[data-euro-tabs] a.on", text: /Qualified players\s*3/
      assert_select "tr[data-euro-qualified]", count: 3
      assert_select "tr[data-euro-qualified='#{@first.id}']" do
        assert_select "td", text: /#{Regexp.escape(@first.name)}/
        assert_select "td", text: /Madrid Open/
        assert_select "td", text: /1st/
        assert_select "[title='Spain']"
      end
      assert_select "tr[data-euro-qualified='#{waiting.id}']", count: 0
      assert_select "[data-euro-figure='qualified'] b", text: /3/
      assert_select "[data-euro-figure='to_win'] b", text: /97/
    end

    test "the payment never shows on the public page" do
      Tickets::MarkPaid.call(by: euro_access(users(:player_one)), ticket: @first)
      TABS.each do |tab|
        get euro_path(tab: tab)

        assert_select "[data-euro-paid]", count: 0
        assert_no_match(/\bpaid\b/i, css_select("[data-euro-page]").text)
      end
    end

    test "a replaced or released player leaves the list" do
      replace = TicketChanges::Ask.call(by: euro_access(users(:player_two)), ticket: @first, kind: "replace",
                                        participant_id: euro_placed(@madrid)[3].id, note: "Cannot travel in June")
      fresh = TicketChanges::Accept.call(by: euro_access(users(:player_one)), request: replace).new_ticket
      release = TicketChanges::Ask.call(by: euro_access(users(:player_four)), ticket: @third, kind: "release",
                                        note: "Cannot travel in June")
      TicketChanges::Accept.call(by: euro_access(users(:player_one)), request: release)
      get euro_path(tab: "qualified")

      assert_select "tr[data-euro-qualified]", count: 2
      assert_select "tr[data-euro-qualified='#{@first.id}']", count: 0
      assert_select "tr[data-euro-qualified='#{@third.id}']", count: 0
      assert_select "tr[data-euro-qualified='#{fresh.id}']"
    end

    test "only a public profile is linked; a private one shows the name alone" do
      open = profile(@first, "public")
      closed = profile(@second, "private")
      get euro_path(tab: "qualified")

      assert_select "tr[data-euro-qualified='#{@first.id}'] a[href^='/p/#{open.handle}']"
      assert_select "tr[data-euro-qualified='#{@second.id}'] a[href^='/p/']", count: 0
      assert_select "tr[data-euro-qualified='#{@second.id}']", text: /#{Regexp.escape(closed.display_name)}/
      assert_no_match(/@#{closed.handle}/, response.body)
    end

    test "search by name and filter by country" do
      get euro_path(tab: "qualified", country: "PT")
      assert_select "tr[data-euro-qualified]", count: 1
      assert_select "tr[data-euro-qualified='#{@third.id}']"

      @first.player.user.update_columns(name: "Zuleica Unique") # rubocop:disable Rails/SkipsModelValidations
      get euro_path(tab: "qualified", q: "zuleica")
      assert_select "tr[data-euro-qualified]", count: 1
      assert_select "tr[data-euro-qualified='#{@first.id}']"

      get euro_path(tab: "qualified", q: "100%_nobody", country: "XX")
      assert_response :success
      assert_select "tr[data-euro-qualified]", count: 0
      assert_select "[data-euro-none]"
    end

    test "the overview shows the latest qualified players, the countries and the most played commanders" do
      commander(@first, "Kinnan, Bonder Prodigy")
      commander(@second, "Kinnan, Bonder Prodigy")
      commander(@third, "Thrasios, Triton Hero / Tymna the Weaver")
      get euro_path

      assert_select "[data-euro-latest] [data-euro-latest-row]", count: 3
      assert_select "[data-euro-latest] a[href='#{euro_path(tab: 'qualified')}']"
      assert_select "[data-euro-countries] [data-euro-country='ES'] b", text: "2"
      assert_select "[data-euro-countries] [data-euro-country='PT'] b", text: "1"
      assert_select "[data-euro-top-commanders] [data-euro-commander]", count: 2
      assert_select "[data-euro-top-commanders] [data-euro-commander]:first-child", text: /Kinnan.*2/m
    end

    test "the metagame counts each commander among the qualified players, partners in either order together" do
      commander(@first, "Tymna the Weaver / Thrasios, Triton Hero")
      commander(@third, "Thrasios, Triton Hero / Tymna the Weaver")
      commander(@second, "Kinnan, Bonder Prodigy")
      get euro_path(tab: "metagame")

      assert_response :success
      assert_select "[data-euro-meta-box]", count: 2
      assert_select "[data-euro-meta-box]:first-child" do
        assert_select "h3", text: /Thrasios, Triton Hero.*Tymna the Weaver/m
        assert_select "[data-players]", text: /2 players/
        assert_select "[data-share]", text: /66\.7%/
      end

      get euro_path(tab: "metagame", country: "PT")
      assert_select "[data-euro-meta-box]", count: 1
      assert_select "[data-euro-meta-box] [data-share]", text: /100%/
    end

    test "before anyone qualifies the tabs say so" do
      Ticket.update_all(state: "sent_back") # rubocop:disable Rails/SkipsModelValidations
      get euro_path(tab: "qualified")
      assert_select "[data-euro-soon]"
      get euro_path(tab: "metagame")
      assert_select "[data-euro-soon]"
      get euro_path
      assert_select "[data-euro-latest]", count: 0
      assert_select "[data-euro-countries]", count: 0
    end

    test "the three languages render every tab" do
      commander(@first, "Kinnan, Bonder Prodigy")
      %w[en pt es].each do |locale|
        TABS.each do |tab|
          get euro_path(tab: tab, locale: locale)

          assert_response :success
          assert_no_match(/translation missing|translation_missing/i, response.body)
        end
      end
    end
  end
end
