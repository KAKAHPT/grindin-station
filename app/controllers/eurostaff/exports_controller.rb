# frozen_string_literal: true

module Eurostaff
  # CSV downloads of what this person sees in Eurostaff: the qualified players and the circuit events' tickets.
  # No e-mail addresses. Every download writes a data_exported audit row.
  class ExportsController < BaseController
    def qualified = send_csv("qualified", Euro::Exports::Qualified.call(visible_events))
    def tickets = send_csv("tickets", Euro::Exports::Tickets.call(visible_events))

    private

    def send_csv(kind, csv)
      Audit.record("data_exported", actor: Current.user, kind: "euro_#{kind}")
      send_data csv, type: "text/csv; charset=utf-8", filename: "euro-#{kind}-#{Date.current.iso8601}.csv"
    end
  end
end
