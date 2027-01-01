# frozen_string_literal: true

require "test_helper"
require Rails.root.join("db/migrate/20270101110000_add_page_to_teams")

class AddPageToTeamsTest < ActiveSupport::TestCase
  test "the teams there are get an address each, the oldest first" do
    %w[Mesa-Quatro Mesa_Quatro !!! Mesa-Quatro-2 ???].each.with_index do |name, day|
      Team.create!(name: name, created_at: Time.utc(2026, 1, 1) + day.days)
    end

    ActiveRecord::Migration.suppress_messages do
      AddPageToTeams.new.down
      AddPageToTeams.new.up
    end

    slugs = Team.connection.select_values("SELECT slug FROM teams ORDER BY created_at")
    assert_equal %w[mesa-quatro mesa-quatro-2 team mesa-quatro-2-2 team-2], slugs
  end
end
