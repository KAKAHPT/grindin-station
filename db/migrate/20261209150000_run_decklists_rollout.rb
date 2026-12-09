# frozen_string_literal: true

# Moxfield decks (2026-12-09): the deploy-day bell notice, sent once (Decklists::Rollout keeps its own done mark).
class RunDecklistsRollout < ActiveRecord::Migration[8.1]
  def up
    Decklists::Rollout.call
  end

  def down; end
end
