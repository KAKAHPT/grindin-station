# frozen_string_literal: true

module Euro
  # What is waiting, for one member of the staff: the requests they have to answer (`mine`) and their own requests
  # waiting above, oldest first. `everything` is the whole circuit, for the site admins' overview.
  class Waiting
    Item = Struct.new(:kind, :subject, :since, :holder, :mine, :section, keyword_init: true)

    def self.everything
      Event.in_circuit.pending.includes(:event, role: [:user, { parent: :user }]).order(:state_since)
        .map do |entry|
        Item.new(kind: :"event_#{entry.state}", subject: entry, since: entry.state_since,
                 holder: entry.holder, mine: false, section: :events)
      end
    end

    def initialize(access)
      @access = access
    end

    def items = @items ||= (to_answer + own).uniq(&:subject).sort_by(&:since)

    # How many things in a section wait for this person.
    def count(section) = items.count { |item| item.mine && item.section == section }

    private

    def entries = Event.in_circuit.includes(:event, role: [:user, { parent: :user }])

    def to_answer
      list = []
      list += entries.where(state: "with_final").to_a if @access.final?
      list += entries.where(state: "with_country", role: @access.role.regionals).to_a if @access.country_to?
      list.map { |entry| item(entry, mine: true) }
    end

    def own
      return [] unless @access.role && !@access.role.final_to?

      entries.pending.where(role: @access.role).map { |entry| item(entry, mine: entry.sent_back?) }
    end

    def item(entry, mine:)
      Item.new(kind: :"event_#{entry.state}", subject: entry, since: entry.state_since, holder: entry.holder,
               mine: mine, section: :events)
    end
  end
end
