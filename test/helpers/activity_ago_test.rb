# frozen_string_literal: true

require "test_helper"

# What happened's short time (owner's dashboard, 2026-12-13): "less than a minute ago" squeezed the line on a phone.
class ActivityAgoTest < ActionView::TestCase
  include OrganizerDashboardHelper

  test "now, minutes, hours, then days" do
    freeze_time do
      assert_equal "now", activity_ago(20.seconds.ago)
      assert_equal "2 min", activity_ago(2.minutes.ago)
      assert_equal "59 min", activity_ago(59.minutes.ago)
      assert_equal "1 h", activity_ago(61.minutes.ago)
      assert_equal "23 h", activity_ago(23.hours.ago)
      assert_equal "2 d", activity_ago(2.days.ago)
    end
  end

  test "in Portuguese" do
    I18n.with_locale(:pt) do
      freeze_time { assert_equal "agora", activity_ago(5.seconds.ago) }
    end
  end
end
