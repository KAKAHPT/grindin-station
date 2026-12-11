# frozen_string_literal: true

require "test_helper"

# What the whole-branch review of phase 1 found: each case here failed before its fix.
class EuroReviewFixesTest < ActionDispatch::IntegrationTest
  include EuroStaff

  setup do
    @final = euro_final_to(users(:player_one))
    @championship = Euro::Championship.current
  end

  test "two people giving the same role at the same moment: the second gets the readable refusal, not an error" do
    organizer = euro_organizer(users(:player_two))
    Euro::Role.define_singleton_method(:create!) { |*| raise ActiveRecord::RecordNotUnique, "duplicate key" }

    error =
      assert_raises(ActiveRecord::RecordInvalid) do
        Euro::Roles::Give.call(by: users(:admin_user), user: organizer.user, role: "country_to", country: "ES")
      end
    assert_includes error.record.errors.full_messages.join,
                    I18n.t("activerecord.errors.models.euro/role.attributes.role.taken")
  ensure
    Euro::Role.singleton_class.send(:remove_method, :create!)
  end

  test "a role is not given to an account whose organizer is suspended" do
    organizer = euro_organizer(users(:player_two))
    organizer.update!(suspended_at: Time.current)

    error =
      assert_raises(ActiveRecord::RecordInvalid) do
        Euro::Roles::Give.call(by: users(:admin_user), user: organizer.user, role: "country_to", country: "ES")
      end
    assert error.record.errors.added?(:event_organizer, :suspended)
  end

  test "a site admin who also holds a role still manages the whole team" do
    admin = users(:admin_user)
    country = euro_country_to(users(:player_two), country: "ES")
    euro_regional_to(admin, parent: country)
    access = Euro::Access.new(admin)

    assert_predicate access, :final?
    euro_sign_in admin
    get eurostaff_team_path
    assert_response :success
    assert_select "td", text: /#{users(:player_one).name}/
  end

  test "asking whether a role can be removed without naming it is a no" do
    assert_not Euro::Access.new(users(:player_one)).can?(:remove_role)
  end

  test "the bell notice of a given role opens Eurostaff" do
    organizer = euro_organizer(users(:player_two))
    Euro::Roles::Give.call(by: users(:admin_user), user: organizer.user, role: "country_to", country: "ES")
    notice = Notification.where(user: organizer.user, kind: "euro_role_given").last
    euro_sign_in organizer.user

    post open_notification_path(notice)

    assert_redirected_to %r{/eurostaff}
  end
end

# The same review, the public page's editor.
class EuroReviewPageFixesTest < ActionDispatch::IntegrationTest
  include EuroStaff

  setup do
    @final = euro_final_to(users(:player_one))
    @championship = Euro::Championship.current
  end

  def save(**attributes)
    patch eurostaff_page_path, params: { championship: attributes }
  end

  test "a schedule day with text but no date is refused and its text stays on the form" do
    euro_sign_in users(:player_one)

    save(name: "Euro", schedule: [{ day: "", title: "Swiss rounds", lines: "09:00 Player meeting" }])

    assert_response :unprocessable_content
    assert_select "input[name='championship[schedule][][title]'][value='Swiss rounds']"
    assert_empty @championship.reload.schedule
  end

  test "a schedule day whose date is not a date is refused" do
    @championship.schedule = [{ "day" => "2028-02-31", "title" => "Swiss" }]

    assert_not @championship.valid?
    assert @championship.errors.added?(:schedule, :day_missing)
  end

  test "removing every day of the schedule clears it" do
    @championship.update!(schedule: [{ "day" => "2028-06-03", "title" => "Swiss rounds", "lines" => [] }])
    euro_sign_in users(:player_one)

    get eurostaff_page_path
    assert_select "input[type=hidden][name='championship[schedule][][day]'][value='']"

    save(name: "Euro", schedule: [{ day: "" }])
    assert_empty @championship.reload.schedule
  end

  test "typed texts have a limit on the server too" do
    { name: 80, season: 20, city: 60, venue: 80, address: 200, about: 5000,
      how_to_qualify: 5000 }.each do |field, limit|
      @championship.assign_attributes(name: "Euro", field => "x" * (limit + 1))
      assert_not @championship.valid?, field
      assert @championship.errors.of_kind?(field, :too_long), field
      @championship.restore_attributes
    end
    role = Euro::Role.new(user: users(:player_two), role: "regional_to", region: "x" * 61)
    role.valid?
    assert role.errors.of_kind?(:region, :too_long)
  end

  test "a latitude without a longitude is refused, both or neither" do
    @championship.assign_attributes(latitude: 41.8, longitude: nil)
    assert_not @championship.valid?
    assert @championship.errors.added?(:longitude, :both_needed)

    @championship.assign_attributes(latitude: 41.8, longitude: 12.4)
    assert_predicate @championship, :valid?
  end

  test "a picture field sent as text (not a file) is ignored" do
    euro_sign_in users(:player_one)

    save(name: "Euro", logo: "not-a-file", banner: "eyJfcmFpbHMiOnt9fQ==--abc", photos: ["zzz"])

    assert_redirected_to eurostaff_page_path
    assert_not @championship.reload.logo.attached?
    assert_empty @championship.photos
  end

  test "a picture's address never carries a quote or a bracket into the page's styles" do
    @championship.banner.attach(io: file_fixture("cover1.jpg").open, filename: "Rome's (final).jpg",
                                content_type: "image/jpeg")
    @championship.photos.attach(io: file_fixture("cover1.jpg").open, filename: "it's (2).jpg",
                                content_type: "image/jpeg")

    get euro_path

    assert_response :success
    styles = css_select("[style]").pluck("style").grep(/url\(/)
    assert_operator styles.size, :>=, 2
    styles.each { |style| assert_equal 2, style.count("'"), style }
  end
end
