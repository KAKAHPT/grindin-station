# frozen_string_literal: true

module ApiKeys
  # The box an organizer pastes on their site: what it can show (their next events, and the standings of what has them:
  # tournaments, leagues, circuits) and the address of the one picked. Only events anybody finds on the site.
  class Box
    include Rails.application.routes.url_helpers

    RECENT = 12 # of each kind, so that a long league stays beside many small tournaments
    Choice = Data.define(:value, :kind, :name, :path)

    def initialize(organizer, picked, locale:)
      @organizer = organizer
      @picked = picked
      @lang = locale.to_s unless locale.to_sym == I18n.default_locale
    end

    def choice = choices.find { |one| one.value == @picked } || choices.first

    def choices
      @choices ||= [Choice.new("next", :next, nil, embed_organizer_path(@organizer.id, lang: @lang))] +
                   events.map { |event| event_choice(event) } + circuits.map { |circuit| circuit_choice(circuit) }
    end

    def grouped = choices.group_by(&:kind)

    private

    def events
      tournaments = recent("Tournament").to_a
      tournaments + recent("League").to_a
    end

    def recent(type)
      Event.public_of(@organizer).where(type: type, id: Round.select(:event_id)).order(start_time: :desc).limit(RECENT)
    end

    def circuits
      return [] unless Features.on?(:circuits) && !@organizer.hidden_by_admin?

      Circuit.for_organizer(@organizer).where(id: CircuitStanding.select(:circuit_id)).order(created_at: :desc)
    end

    def event_choice(event)
      league = event.is_a?(League)
      path = league ? embed_league_path(event.slug, lang: @lang) : embed_tournament_path(event.slug, lang: @lang)
      Choice.new("e-#{event.id}", league ? :leagues : :tournaments, event.name, path)
    end

    def circuit_choice(circuit)
      Choice.new("c-#{circuit.id}", :circuits, circuit.name, embed_circuit_path(circuit.id, lang: @lang))
    end
  end
end
