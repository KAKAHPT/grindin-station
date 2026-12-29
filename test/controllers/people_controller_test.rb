# frozen_string_literal: true

require "test_helper"

# The names offered under a field while one types (GET /people).
class PeopleControllerTest < ActionDispatch::IntegrationTest # rubocop:disable Metrics/ClassLength
  include RateLimitStore

  setup do
    @owner = users(:organizer_user)
    @event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @marta = person("Marta Sousa", country: "PT")
    @team = Team.create!(name: "Lisbon Lords", owner: @marta)
    @team.memberships.create!(user: @marta, status: "accepted")
  end

  def person(name, **)
    User.create!(name: name, email_address: "#{name.parameterize}@example.org", password: "password123", **)
  end

  def sign_in(user)
    post(session_path, params: { session: { email_address: user.email_address, password: "password123" } })
  end

  def look(text, **place)
    get people_path(q: text, **place), as: :json
    response.parsed_body
  end

  test "the event's owner sees name, handle and country, never an e-mail" do
    sign_in @owner
    rows = look("mart", for: "staff", id: @event.id)

    assert_equal(
      [{ "id" => @marta.id, "name" => "Marta Sousa", "line" => "@#{@marta.handle} · Portugal", "pic" => nil,
         "note" => nil }], rows
    )
    assert_no_match(/@example/, response.body)
    assert_match "no-store", response.headers["Cache-Control"]
  end

  test "private, blocked and removed accounts, and oneself, are not offered" do
    person("Marta Privada", visibility: "private")
    person("Marta Bloqueada").update!(blocked_at: Time.current)
    Accounts::Anonymize.call(user: person("Marta Removida"))
    sign_in @owner

    assert_equal ["Marta Sousa"], look("marta", for: "staff", id: @event.id).pluck("name")
    assert_empty look(@owner.name, for: "staff", id: @event.id)
  end

  test "whoever is on the staff already says so" do
    @event.event_staff.create!(user: @marta, role: "judge")
    sign_in @owner

    assert_equal [I18n.t("people.on_staff")], look("marta", for: "staff", id: @event.id).pluck("note")
  end

  test "nobody else looks people up: visitors, players, staff, another organizer" do
    look("marta", for: "staff", id: @event.id)
    assert_redirected_to new_session_path

    helper = person("Rui Ajuda")
    @event.event_staff.create!(user: helper, role: "organizer")
    other = person("Outro Organizador")
    EventOrganizer.create!(user: other)
    [helper, other, users(:player_one)].each do |user|
      sign_in user
      [{ for: "staff", id: @event.id }, { for: "team", id: @team.id }, { for: "staff" }, { for: "x", id: @event.id },
       {}].each do |place|
        look("marta", **place)
        assert_response :not_found, place.inspect
      end
    end
  end

  test "the captain is offered public profiles only, with who is in the team or waiting" do
    person("Paulo Publico")
    invited = person("Paulo Convidado")
    person("Paulo Reservado", visibility: "participants")
    @team.memberships.create!(user: invited, status: "invited")
    member = person("Paulo Membro")
    @team.memberships.create!(user: member, status: "accepted")
    sign_in @marta

    rows = look("paulo", for: "team", id: @team.id)
    assert_equal([["Paulo Convidado", I18n.t("people.waiting")], ["Paulo Membro", I18n.t("people.in_team")],
                  ["Paulo Publico", nil]], rows.map { |row| row.values_at("name", "note") })
  end

  test "with teams off the captain's search is not there" do
    Features.switch!(:teams, false)
    sign_in @marta
    look("paulo", for: "team", id: @team.id)
    assert_response :not_found
  end

  test "a hundred and twenty lookups a minute per person" do
    sign_in @owner
    with_memory_rate_limit_store do
      120.times { look("ma", for: "staff", id: @event.id) }
      assert_response :success
      look("ma", for: "staff", id: @event.id)
      assert_response :too_many_requests
    end
  end

  test "the answer takes the same few questions to the database however many people it has" do
    sign_in @owner
    look("marta", for: "staff", id: @event.id)
    one = count_queries { look("marta", for: "staff", id: @event.id) }
    5.times { |n| person("Marta Mais #{n}") }
    assert_equal(one, count_queries { assert_equal 6, look("marta", for: "staff", id: @event.id).size })
  end

  def count_queries(&block)
    count = 0
    ActiveSupport::Notifications.subscribed(lambda { |*, payload|
      count += 1 unless payload[:name].in?(%w[SCHEMA TRANSACTION])
    }, "sql.active_record", &block)
    count
  end

  test "the picture and the country come only with a profile the viewer may open" do
    paula = person("Paula Reservada", visibility: "participants", country: "PT")
    picture = Rails.root.join("app/assets/images/road/cedh-euro-logo.webp")
    [paula, @marta].each { |one| one.avatar.attach(io: picture.open, filename: "a.webp", content_type: "image/webp") }
    sign_in(@owner)

    assert_equal(["@#{paula.handle}", nil], look("paula", for: "staff", id: @event.id).sole.values_at("line", "pic"))
    marta = look("marta", for: "staff", id: @event.id).sole
    assert_match(/Portugal/, marta["line"])
    assert_predicate marta["pic"], :present?
  end
end
