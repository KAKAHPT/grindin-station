# frozen_string_literal: true

# Inside a tournament or a league (player side), the top bar's site menu starts with the event's own pages, so a
# player who taps it by mistake finds their way back (owner, 2026-12-13). A page calls this before the layout draws
# the top bar; pages that do not keep the plain site menu.
module TopbarEventMenuHelper
  # tabs: the same list the event's Menu button opens ({ label:, path:, active:, icon: }).
  def topbar_event_menu(title, tabs)
    content_for :topbar_event_menu, render("shared/topbar_event_menu", title: title, tabs: tabs)
  end
end
