# frozen_string_literal: true

module Euro
  # What is waiting, for one member of the staff: what they have to deal with (`mine`) and their own requests
  # waiting above, oldest first. `everything` is the whole circuit, for the site admins' overview.
  class Waiting
    # kind: what waits; subject: the record; entry: its circuit event; number: how many (tickets), when it is a sum.
    Item =
      Struct.new(:kind, :subject, :entry, :since, :holder, :mine, :section, :number, keyword_init: true) do
        def name = entry&.event&.name
      end

    def self.everything = (Requests.new(nil).everything + Winning.new(nil).everything).sort_by(&:since)

    def initialize(access)
      @access = access
    end

    def items
      @items ||= (Requests.new(@access).items + Winning.new(@access).items)
        .uniq { |item| [item.kind, item.subject] }.sort_by(&:since)
    end

    # How many things in a section wait for this person's answer (tickets not paid yet are no request).
    def count(section) = items.count { |item| item.mine && item.section == section && item.kind != :not_paid }
  end
end
