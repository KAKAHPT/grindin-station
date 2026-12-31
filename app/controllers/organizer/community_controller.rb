# frozen_string_literal: true

module Organizer
  # Organizer mode → Community: who plays the organizer's tournaments (Organizers::Community), under one head with five
  # tabs. Inviting and writing to them open their own windows (CommunityInvitationsController,
  # CommunityMessagesController).
  class CommunityController < OrganizerController
    require_organizer
    layout "application"

    TABS = %w[players champions euro metagame statistics].freeze
    LIST = %i[q country regularity seen sort dir page].freeze

    def show
      @community = Organizers::Community.new(current_organizer)
      return unless @community.any?

      @tabs = @community.euro_tickets.any? ? TABS : TABS - ["euro"]
      @tab = @tabs.find { |tab| tab == params[:tab] } || TABS.first
      load_tab
    end

    private

    def load_tab
      case @tab
      when "players" then load_players
      when "champions" then load_champions
      when "metagame" then load_metagame
      when "statistics" then load_statistics
      end
    end

    def load_players
      @list = Organizers::Community::List.new(@community, params.permit(*LIST))
      @page = @list.page
      load_people(@page.to_a)
    end

    def load_champions
      @champions = @community.champions.rows
      load_people(@champions.filter_map(&:member))
    end

    # What the rows and their menus show: the pictures, the events to invite to and who stands where in them.
    def load_people(members)
      @people = @community.people(members)
      @events = Community::Invite.events(current_user).to_a
      @answers = Community::Answers.new(@events, members.map(&:user_id))
    end

    # One tournament after the other is read the same way (each kept afterwards): alike enough to read as an N+1.
    def load_metagame
      Prosopite.pause
      @site = @community.metagame(params.permit(:period))
      @commanders = @site.commanders
      @meta_champions = @site.champions
      @arts = @site.arts
    ensure
      Prosopite.resume
    end

    def load_statistics
      @statistics = @community.statistics
      @months = @statistics.months(params[:months].to_i)
      @highest = @statistics.highest
      @people = @community.people(@highest)
    end
  end
end
