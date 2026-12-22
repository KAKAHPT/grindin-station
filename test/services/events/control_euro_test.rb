# frozen_string_literal: true

require "test_helper"

module Events
  # A canceled event gives its championship tickets back: it returns only while they still fit.
  class ControlEuroTest < ActiveSupport::TestCase
    include EuroCircuit

    test "refused once its tickets went to other events" do
      euro_seats(100)
      euro_pool("ES", 50)
      role = euro_regional_to
      role.update!(tickets: 10)
      event = euro_accepted(role, tickets: 10).event
      admin = users(:admin_user)

      assert_nil Control.take(event, "cancel", by: admin)
      role.update!(tickets: 5)

      assert_equal "euro_tickets", Control.take(event, "restore", by: admin)
      assert_predicate event.reload, :canceled?

      role.update!(tickets: 10)

      assert_nil Control.take(event, "restore", by: admin)
      assert_predicate event.reload, :registration_open?
    end

    test "an ended regional role takes them out of the country's pool" do
      euro_seats(100)
      euro_pool("ES", 50)
      role = euro_regional_to
      role.update!(tickets: 10)
      event = euro_accepted(role, tickets: 10).event
      admin = users(:admin_user)
      Control.take(event, "cancel", by: admin)
      assert Euro::Roles::Remove.call(by: admin, role: role)
      assert_equal 0, role.reload.tickets

      assert_nil Control.take(event, "restore", by: admin)
      assert_equal 10, role.reload.tickets

      Control.take(event, "cancel", by: admin)
      euro_pool("ES", 5)

      assert_equal "euro_tickets", Control.take(event, "restore", by: admin)
    end
  end
end
