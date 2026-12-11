# frozen_string_literal: true

module Euro
  # Country by country, for the site admins: the country TO, the tickets it has, how many are already in events
  # or with regional TOs, how many are free, its circuit events and its qualified players. Most tickets first.
  class Countries
    Row = Struct.new(:code, :role, :pool, :in_events, :free, :events, :qualified, keyword_init: true)

    def initialize(ledger = Ledger.new)
      @ledger = ledger
    end

    def rows
      codes = @ledger.pools.keys | events.keys
      Role.country_rows(codes).map { |code, role| row(code, role) }.sort_by { |row| [-row.pool, row.code] }
    end

    private

    def events = @events ||= Event.accepted.group(:country).count
    def qualified = @qualified ||= Qualified.new.by_country.to_h

    def row(code, role)
      Row.new(code: code, role: role, pool: @ledger.pool(code), in_events: @ledger.committed(code),
              free: @ledger.pool_free(code), events: events.fetch(code, 0), qualified: qualified.fetch(code, 0))
    end
  end
end
