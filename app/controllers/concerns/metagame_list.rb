# frozen_string_literal: true

# The open tab of a Metagame page (?tab=, ?q=, ?all=1) for metagame/_list: @list and its pictures, @arts.
module MetagameList
  private

  def load_metagame_list(source, search: true)
    given = params.permit(:tab, :q, :all)
    @list = Metagame::List.new(source, tab: given[:tab], query: (given[:q] if search), all: given[:all] == "1")
    @arts = CommanderArt.for(@list.commander_names)
  end
end
