# frozen_string_literal: true

Rails.application.routes.draw do
  # No direct uploads: every upload goes through a signed-in form that validates the file, while Active Storage's
  # own routes would let anyone write blobs to disk without an account. The app's routes are matched before the
  # engine's, so these two answer 404; the GET routes that serve blobs and variants stay Active Storage's.
  scope ActiveStorage.routes_prefix do
    not_found = ->(_env) { [404, { "content-type" => "text/plain" }, ["Not Found"]] }
    match "direct_uploads", to: not_found, via: :all
    put "disk/:encoded_token", to: not_found
  end

  # kamal-proxy health check: 200 when the app boots, 500 otherwise.
  get "up" => "rails/health#show", as: :rails_health_check
  # Search engines: robots.txt points at the sitemap (staging blocks both in Staging::Gate).
  get "robots.txt", to: "robots#show", as: :robots, format: false
  get "llms.txt", to: "robots#llms", as: :llms, format: false
  get "sitemap.xml", to: "sitemaps#show", as: :sitemap, defaults: { format: :xml }
  # Phone notices (Push): the worker that shows them, what the site is called on a Home Screen, and the account's
  # switch. Served here and not from public/, whose files are kept for a year.
  constraints(->(_request) { Push.configured? }) do
    get "service-worker.js", to: "rails/pwa#service_worker", as: :service_worker, defaults: { format: :js }
    get "manifest.webmanifest", to: "rails/pwa#manifest", as: :web_manifest, defaults: { format: :json }
    resources :phone_notices, only: %i[create destroy], path: "account/phone-notices"
  end
  # Content security policy violation reports (see config/initializers/content_security_policy.rb).
  post "csp-reports", to: "csp_reports#create", as: :csp_reports

  # The Grindin bot (module discord): Discord's signed interactions.
  constraints(Features.constraint(:discord)) do
    post "discord/interactions", to: "discord/interactions#create", as: :discord_interactions
  end

  # Stream Kit: the page inside OBS (live), the dock that controls it, and /stream, where a phone connects a dock.
  constraints(Features.constraint(:stream_kit)) do
    get "stream", to: "stream_kit/connections#show", as: :stream_connect
    post "stream", to: "stream_kit/connections#create"
    scope "stream/live", controller: "stream_kit/live", as: :stream_live do
      get "/", action: :show
      get "state", action: :state
      post "ping", action: :ping
      get "caster", action: :caster
      get "caster_link", action: :caster_link
    end
    scope "stream/dock", controller: "stream_kit/dock", as: :stream_dock do
      get "/", action: :show
      get "state", action: :state
      post "session", action: :sign_in
      delete "session", action: :sign_out
      post "continue", action: :continue
      post "pairing", action: :pair
      post "pairing/collect", action: :collect
      post "event", action: :open
      delete "event", action: :leave
      post "act", action: :act
      post "brand", action: :brand
      post "sponsors", action: :add_sponsor
      delete "sponsors/:id", action: :remove_sponsor, as: :sponsor
      post "report", action: :report
    end
  end

  resource :session, only: %i[new create destroy]
  post "locale", to: "locales#update", as: :locale
  get "/auth/:provider/callback", to: "omniauth_callbacks#create", as: :omniauth_callback,
                                  constraints: { provider: /google_oauth2|discord/ }
  get "/auth/failure", to: "omniauth_callbacks#failure", as: :omniauth_failure
  resources :passwords, param: :token, only: %i[new create edit update]
  resources :registrations, only: %i[new create]
  # The address a refused sign-up stays on: asked for again (reload, Back, another language) it is the form.
  get "registrations", to: redirect("/registrations/new")
  resources :confirmations, only: %i[new create show], param: :token
  resource :account, only: %i[show update destroy] do
    resource :banner, only: :update, controller: "account_banners"
  end
  constraints(Features.constraint(:judges)) do
    resource :judge_request, only: %i[new create], path: "account/judge"
    resource :judge_application, only: %i[create destroy], path: "events/:event_id/judge_application",
                                 as: :event_judge_application
  end
  constraints(Features.constraint(:teams)) do
    resources :teams, only: %i[create show edit update], param: :slug
    resources :team_memberships, only: %i[create update destroy]
  end
  delete "/account/identities/:id" => "accounts#unlink_identity", as: :unlink_identity
  # cedhpt.com link (2026-12-11): confirm page, confirm, unlink from /account (see CedhptLink).
  get "/link/cedhpt", to: "cedhpt_links#show", as: :cedhpt_link
  post "/link/cedhpt", to: "cedhpt_links#create"
  delete "/account/cedhpt_link", to: "cedhpt_links#destroy", as: :account_cedhpt_link
  get "/p/:handle", to: "profiles#show", as: :profile, constraints: { handle: /[a-z0-9-]+/ }
  get "/privacy", to: "pages#privacy", as: :privacy
  get "/about", to: "pages#about", as: :about
  # The API for organizers' sites (2026-12-26): how it is used, and the box to paste (its organizer by id: an @ can
  # change hands).
  constraints(Features.constraint(:api)) do
    get "/developers", to: "pages#developers", as: :developers
    scope "/embed", controller: "embeds", as: :embed do
      get "o/:id", action: :organizer, as: :organizer
      get "t/:slug", action: :tournament, as: :tournament
      # Blocks, not constraints: on the line, which would replace the one around (the box open with the API off).
      constraints(Features.constraint(:leagues)) { get "leagues/:slug", action: :league, as: :league }
      constraints(Features.constraint(:circuits)) { get "circuits/:id", action: :circuit, as: :circuit }
    end
  end
  # Modules that can be paused (config/features.yml): while one is off its routes do not match, so they answer 404.
  get "/fairness", to: "pages#fairness", as: :fairness, constraints: Features.constraint(:fairness)
  get "/metagame", to: "site_metagame#show", as: :metagame, constraints: Features.constraint(:metagame)
  constraints(Features.constraint(:organizers)) do
    get "/organizers", to: "organizers#index", as: :organizers
    get "/o/:handle", to: "organizers#show", as: :organizer_profile, constraints: { handle: /[a-z0-9-]+/ }
  end
  # Organizers can be followed with the feed off (their new events ring the bell); players only with it on.
  constraints(->(_request) { Follow.on? }) do
    post "/follows/:handle", to: "follows#create", as: :follow, constraints: { handle: /[a-z0-9-]+/ }
    delete "/follows/:handle", to: "follows#destroy", constraints: { handle: /[a-z0-9-]+/ }
  end
  constraints(Features.constraint(:feed)) do
    get "/feed", to: "posts#index", as: :feed
    resources :posts, only: %i[create destroy], path: "feed/posts", as: :feed_posts do
      post :like, on: :member
      post :report, on: :member
    end
  end
  resources :notifications, only: :index do
    post :mark_all_read, on: :collection
    get :popover, on: :collection
    patch :dismiss, on: :member
    post :open, on: :member
  end

  resources :tournaments, only: %i[index show] do
    resources :rounds, only: :show

    resources :event_participants, except: :show do
      collection do
        patch "check_in"
        patch "accept_invite"
        patch "decline_invite"
        # The invited player's "I can't go" (circuit final, 2026-12-17).
        patch "decline_invitation"
      end
    end
  end

  constraints(Features.constraint(:leagues)) do
    resources :leagues, only: %i[index show] do
      get "calendar.ics", on: :member, to: "event_calendars#league", as: :calendar, format: false
      resources :rounds, only: :show
      get "standings/:participant_id", to: "league_players#show", as: :standing_player
      resources :tables, only: :create, controller: "league_tables" do
        member do
          %i[join leave close start_three report confirm correction cancel clock judge].each { |action| post action }
        end
      end
      resources :cut_pods, only: [], controller: "league_cut_pods" do
        member { post :report }
      end
      resource :registration, only: %i[create update destroy], controller: "league_registrations"

      resources :event_participants, except: :show
    end
  end

  # The share dialog's QR code of a page of this site (2026-12-11).
  get "/share/qr", to: "share_qr#show", as: :share_qr
  get "/t/:slug", to: "play/events#show", as: :play_event
  get "/t/:slug/calendar.ics", to: "event_calendars#tournament", as: :play_calendar, format: false
  scope "/t/:slug", module: :play, as: :play do
    get "me", to: "tables#show"
    get "timer", to: "timers#show"
    get "screen", to: "timers#screen"
    get "pairings", to: "pairings#show"
    get "standings", to: "standings#show"
    get "standings/:participant_id", to: "standings#player", as: :standing_player
    get "metagame", to: "metagame#show"
    get "metagame/:participant_id", to: "metagame#deck", as: :metagame_deck
    resources :pods, only: [] do
      get "report/new", to: "reports#new"
      post "report", to: "reports#create"
      post "confirm", to: "reports#confirm"
      post "contest", to: "reports#contest"
    end
    resources :judge_calls, only: :create
  end

  # Emergency mode (module no_internet): the data of its page. While the module is off only an event that a computer
  # already holds can still be updated or taken back (NoInternet.reachable?).
  scope "no-internet", module: :no_internet, as: :no_internet do
    get "/", to: "pages#show", as: :page, constraints: ->(_request) { NoInternet.page? }
    # Always there: with the module off it is the script that takes the page out of the computers that kept it.
    get "worker.js", to: "pages#worker", as: :worker, format: false
    constraints(Features.constraint(:no_internet)) do
      get "bundle", to: "bundles#show", as: :bundle
      get "events/:event_id/copy", to: "events#copy", as: :event_copy
    end
    constraints(->(request) { NoInternet.reachable?(request.path_parameters[:event_id]) }) do
      get "events/:event_id", to: "events#show", as: :event
      post "events/:event_id/hold", to: "holds#create", as: :event_hold
      delete "events/:event_id/hold", to: "holds#destroy"
      post "events/:event_id/updates", to: "updates#create", as: :event_updates
      get "events/:event_id/updates/:id", to: "updates#show", as: :event_update
      patch "events/:event_id/updates/:id", to: "updates#update"
    end
  end

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      get "events/:slug/standings", to: "events#standings", as: :event_standings
      get "events/:slug/rounds", to: "events#rounds", as: :event_rounds
      get "events/:slug/info", to: "events#info", as: :event_info
      get "organizers/:handle/events", to: "organizer_events#index", as: :organizer_events,
                                       constraints: { handle: /[a-z0-9-]+/ }
      # cedhpt.com's ECL Live page: an organizer's leagues, over ones too, and one league game by game.
      constraints(Features.constraint(:leagues)) do
        get "organizers/:handle/leagues", to: "organizer_events#leagues", as: :organizer_leagues,
                                          constraints: { handle: /[a-z0-9-]+/ }
        get "leagues/:slug/live", to: "leagues#live", as: :league_live
      end
      # Only with a key (ApiKey).
      constraints(Features.constraint(:api)) do
        get "tournaments", to: "tournaments#index", as: :tournaments
        get "players/:handle", to: "players#show", as: :player, constraints: { handle: /[a-z0-9-]+/ }
        constraints(Features.constraint(:circuits)) do
          get "organizers/:handle/circuits", to: "circuits#index", as: :organizer_circuits,
                                             constraints: { handle: /[a-z0-9-]+/ }
          get "circuits/:id/standings", to: "circuits#standings", as: :circuit_standings
        end
      end
      get "admin/summary", to: "admin_summary#show", as: :admin_summary
      # cedhpt.com's server: claim a confirmed link, then read or end it with its token (CedhptLink).
      post "cedhpt_links/claim", to: "cedhpt_links#claim", as: :cedhpt_link_claim
      get "cedhpt_links/me", to: "cedhpt_links#show", as: :cedhpt_link_me
      delete "cedhpt_links/me", to: "cedhpt_links#destroy"
    end
  end

  get "/events/upcoming", to: "events#upcoming", as: :upcoming_events
  resources :events, only: %i[index] do
    # Saved events (2026-12-09): POST saves, DELETE unsaves.
    resource :save, only: %i[create destroy], controller: "saved_events"
  end
  get "/my-events", to: "my_events#index", as: :my_events
  resources :decks, only: %i[index create destroy] do
    patch :refresh, on: :member
    get :preview, on: :member
    # My decks' card views (2026-12-09): the stored cards in the deck_cards frame, never Moxfield.
    get :cards, on: :member
  end
  resources :circuits, only: %i[index show], constraints: Features.constraint(:circuits) do
    resource :save, only: %i[create destroy], controller: "saved_circuits"
    # The standings' side panel: one player's events and points in the circuit.
    get "players/:player_id", on: :member, action: :player, as: :player
    # The circuit's Metagame tab: the site Metagame page over the circuit's tournaments (module `metagame`).
    get :metagame, on: :member, constraints: Features.constraint(:metagame)
  end
  get "/rankings", to: "rankings#show", as: :rankings, constraints: Features.constraint(:rankings)
  # Road to the cEDH European Championship.
  get "/road-to-euro", to: "road#show", as: :road, constraints: Features.constraint(:road)
  # cEDH European Championship.
  constraints(Features.constraint(:euro)) do
    get "/euro", to: "euro/pages#show", as: :euro
    get "/euro/news/:slug", to: "euro/articles#show", as: :euro_article
    namespace :eurostaff do
      root "overview#show"
      get "team", to: "team#index"
      get "organization", to: "organization#show"
      post "team/members", to: "team#create", as: :team_members
      delete "team/members/:id", to: "team#destroy", as: :team_member
      patch "acting", to: "acting#update"
      patch "viewing", to: "viewing#update"
      get "page", to: "page#edit"
      patch "page", to: "page#update"
      get "events", to: "events#index"
      post "events", to: "events#create"
      post "events/:id/more", to: "ticket_requests#create", as: :event_more
      patch "more/:id/:step", to: "ticket_requests#update", as: :more_step
      get "events/:id/give", to: "event_tickets#show", as: :event_give
      post "events/:id/give", to: "event_tickets#create"
      patch "events/:id/close", to: "event_tickets#close", as: :event_close
      patch "events/:id/lower", to: "event_tickets#lower", as: :event_lower
      patch "events/:id/:step", to: "events#update", as: :event_step
      get "qualified", to: "qualified#index"
      get "qualified/export", to: "exports#qualified", as: :qualified_export, constraints: { format: "csv" }
      get "tickets/export", to: "exports#tickets", as: :tickets_export, constraints: { format: "csv" }
      post "qualified/:id/change", to: "ticket_changes#create", as: :qualified_change
      patch "qualified/:id/:step", to: "qualified#update", as: :qualified_step
      patch "changes/:id/:step", to: "ticket_changes#update", as: :change_step
      resources :articles, only: %i[index new create edit update destroy]
      patch "articles/:id/:step", to: "articles#step", as: :article_step,
                                  constraints: { step: /publish|unpublish|send|send_back/ }
      get "tickets", to: "tickets#index"
      patch "tickets/pool", to: "tickets#pool", as: :ticket_pool
      patch "tickets/total", to: "tickets#total", as: :ticket_total
      patch "tickets/shares/:id", to: "tickets#share", as: :ticket_share
    end
  end

  namespace :admin do
    root "dashboard#show"
    resources :waiting_dismissals, only: :create
    resources :modules, only: %i[index update]
    resources :formats, only: %i[index update]
    resources :announcements, only: %i[index create] do
      patch :take_down, on: :member
    end
    get "audit", to: "audit_events#index", as: :audit
    resources :accounts, only: %i[index destroy] do
      post :resend_confirmation, on: :member
      patch :block, on: :member
      patch :unblock, on: :member
    end
    resources :errors, only: %i[index show], param: :fingerprint do
      post :resolve, on: :member
    end
    # An event's own page: correct a few fields; step = close, reopen, cancel or restore (Events::Control).
    resources :events, only: %i[show update], controller: "event_control" do
      patch :step, on: :member
    end
    resources :events, only: %i[index] do
      patch :featured, on: :member
      patch :tier, on: :member
      patch :metagame, on: :member
      patch :on_site, on: :member
    end
    constraints(Features.constraint(:circuits)) do
      resources :circuits, only: %i[index] do
        patch :featured, on: :member
      end
    end
    constraints(Features.constraint(:feed)) do
      get "feed", to: "feed#index", as: :feed
      patch "feed/pause", to: "feed#pause", as: :pause_feed
      patch "feed/posting", to: "feed#posting", as: :feed_posting
      patch "feed/:id/keep", to: "feed#keep", as: :keep_feed
      delete "feed/:id/remove", to: "feed#remove", as: :remove_feed
    end
    constraints(Features.constraint(:api)) do
      resources :api_keys, only: %i[index create destroy], path: "api" do
        patch :asking, on: :collection
        member do
          patch :give_access
          patch :decline
        end
      end
    end
    constraints(Features.constraint(:stream_kit)) do
      resources :stream_kits, only: %i[index create update], path: "stream-kit"
      patch "stream-kit/reports/:id", to: "stream_kits#solve", as: :stream_kit_report
      patch "stream-kit/requests/:id/decline", to: "stream_kits#decline", as: :decline_stream_kit_request
    end
    # Take a tournament off the Road to Euro (to=out) or put it back (to=in).
    patch "road/events/:id", to: "road_events#update", as: :road_event, constraints: Features.constraint(:road)
    constraints(Features.constraint(:euro)) do
      namespace :euro do
        root "overview#show"
        resources :permissions, only: %i[index update]
        resources :roles, only: %i[index create destroy]
        get "activity", to: "activity#index", as: :activity
        get "organization", to: "organization#show"
      end
    end
    constraints(Features.constraint(:rankings)) do
      get "invitational", to: "invitational#show", as: :invitational
      get "invitational/export.csv", to: "invitational#export", as: :invitational_export, format: false
    end
    # The approve/decline id is the waiting-list signup's, the others' the EventOrganizer's.
    resources :organizers, only: :index do
      member do
        patch :approve
        patch :decline
      end
    end
    patch "organizers/:id/suspend", to: "organizers#suspend", as: :suspend_organizer
    patch "organizers/:id/on_site", to: "organizers#on_site", as: :on_site_organizer
    patch "organizers/:id/restore", to: "organizers#restore", as: :restore_organizer
    # Judge badge requests (judge profile, 2026-12-09); the id is the JudgeRequest's.
    resources :judges, only: :index do
      member do
        patch :approve
        patch :decline
        patch :revoke
      end
    end
  end

  namespace :organizer do
    root "dashboard#show"
    constraints(Features.constraint(:api)) do
      resource :api, only: %i[show create update], controller: "api_keys" do
        post :ask
      end
    end
    constraints(Features.constraint(:stream_kit)) do
      resource :stream_kit, only: %i[show update], path: "stream-kit" do
        get "scenes/:system", action: :scenes, as: :scenes
        get "preview/:screen", action: :preview, as: :preview
        post :ask
        post :new_link
        post :sponsors, action: :create_sponsor
        delete "sponsors/:id", action: :destroy_sponsor, as: :sponsor
        delete "docks/:id", action: :disconnect, as: :dock
      end
    end
    # The players of the organizer's tournaments; window: the question before an invitation or a message goes.
    constraints(Features.constraint(:community)) do
      resource :community, only: :show, controller: "community"
      scope "community", as: :community do
        resources :invitations, only: :create, controller: "community_invitations" do
          post :window, on: :collection
        end
        resources :messages, only: :create, controller: "community_messages" do
          post :window, on: :collection
        end
      end
    end
    get "dashboard/export", to: "dashboard#export", as: :dashboard_export, defaults: { format: :csv }
    resources :activity_dismissals, only: :create do
      post :dismiss_all, on: :collection
    end
    resource :about, only: %i[edit update], controller: "about", constraints: Features.constraint(:organizers)
    resource :settings, only: %i[show update]
    resource :subscription, only: :show
    # Invitations to organize another's event together, as the organization answers them (2026-12-21).
    resources :collaborations, only: :index do
      member do
        patch :accept
        patch :decline
        patch :leave
      end
    end

    resources :tournaments, except: :destroy do
      get :preview, on: :collection, to: "previews#new"
      member do
        get :preview, to: "previews#show"
        patch :reopen
        patch :road_tickets, to: "road_tickets#update", constraints: Features.constraint(:road)
        %w[players melee standings rounds pairings].each do |kind|
          get "export/#{kind}", to: "exports##{kind}", as: "export_#{kind}"
        end
        get "export/sheet", to: "exports#sheet", as: :export_sheet
      end
      resources :staff, only: %i[index create destroy] do
        patch :head_judge, on: :member, constraints: Features.constraint(:judges)
      end
      resources :invitations, only: %i[index create destroy]
      resources :collaborations, only: %i[create destroy], controller: "event_collaborations"
      constraints(Features.constraint(:judges)) do
        resources :judge_applications, only: [] do
          %i[accept decline].each { |answer| patch answer, on: :member }
        end
      end
      resources :messages, only: :create, controller: "event_messages"
      resources :decklists, only: :show
      resources :judge_calls, only: %i[index create] do
        patch :bell, on: :collection
        member do
          patch :acknowledge
          patch :assign
          patch :ask_head
          patch :take_back
          patch :timer
          patch :give_time
          patch :close
        end
      end
      # Judge Center tools (2026-12-12): notes, marks on a table, the player and table sheets, deck checks, messages to
      # the staff.
      resources :judge_notes, only: :create
      resources :judge_marks, only: %i[create destroy]
      resources :judge_sheets, only: :show
      resource :infraction_document, only: :show
      resource :infraction_log, only: :show
      resources :table_sheets, only: :show
      resources :deck_checks, only: %i[new create]
      resources :staff_messages, only: :create
      resources :infractions, only: %i[new create]
      resources :event_participants, except: %i[show edit] do
        member do
          %i[check_in undo_check_in mark_paid mark_unpaid drop promote invite fix_table seat].each do |action|
            patch action
          end
        end
        get :search, on: :collection
        patch :check_in_all, on: :collection
        patch :promote_next, on: :collection
        resources :infractions, only: %i[index destroy]
      end
      resources :rounds, except: %i[new create edit] do
        member do
          get :print
          get :slips
          patch :finished_tables
        end
        resources :seatings, only: [] do
          patch :swap, on: :collection
        end
        resources :pods, only: [] do
          patch :extra_time, on: :member
          resources :results, only: %i[new create] do
            post :timeout, on: :collection
          end
          resources :infractions, only: %i[new create]
        end
      end
    end

    constraints(Features.constraint(:leagues)) do
      # Discord comes back here after Add to Discord (registered as a redirect URI of the Discord application).
      get "discord/callback", to: "league_discord#callback", as: :discord_callback,
                              constraints: Features.constraint(:discord)
      resources :leagues, except: :destroy do
        get :preview, on: :collection, to: "previews#league"
        member do
          patch :transition
          patch "tables/:table_id/cancellation", action: :decide_cancel, as: :table_cancellation
          patch "pods/:pod_id/result", action: :enter_result, as: :pod_result
          patch "tables/:table_id/correction", action: :decide_correction, as: :table_correction
          patch "cut_rounds/:round_id/close", action: :close_cut_round, as: :close_cut_round
          patch "tables/:table_id/cancel", action: :cancel_table, as: :cancel_table
          patch "participants/:participant_id/drop", action: :drop_participant, as: :drop_participant
          patch "participants/:participant_id/readmit", action: :readmit_participant, as: :readmit_participant
          patch "participants/:participant_id/paid", action: :paid_participant, as: :paid_participant
          post "staff", action: :add_staff, as: :staff
          delete "staff/:staff_id", action: :remove_staff, as: :remove_staff
          patch "staff/:staff_id/head_judge", action: :head_judge_staff, as: :head_judge_staff,
                                              constraints: Features.constraint(:judges)
          %w[players melee standings rounds].each do |kind|
            get "export/#{kind}", to: "exports##{kind}", as: "export_#{kind}"
          end
        end
        resources :messages, only: :create, controller: "event_messages"
        resources :decklists, only: :show
        resources :collaborations, only: %i[create destroy], controller: "event_collaborations"
        constraints(Features.constraint(:judges)) do
          resources :judge_applications, only: [] do
            %i[accept decline].each { |answer| patch answer, on: :member }
          end
        end
        # A player's sheet on the Players tab and their suspension from tables (2026-12-21).
        resources :players, only: :show, controller: "league_players" do
          patch :suspension, to: "league_players#suspend"
          delete :suspension, to: "league_players#lift"
        end
        # The league's Discord tab (organizer only, module discord): Add to Discord, its settings, Disconnect.
        constraints(Features.constraint(:discord)) do
          resource :discord, only: %i[update destroy], controller: "league_discord" do
            get :connect
          end
        end
        # The league's Judge Center is a tab of its page (organizer_league_path tab: "judge"); these work its calls.
        resources :judge_calls, only: :create do
          patch :bell, on: :collection
          member do
            %i[acknowledge assign ask_head take_back timer give_time close].each { |action| patch action }
          end
        end
        # Judge Center tools (2026-12-12): notes, marks on a table, the player and table sheets, deck checks, messages
        # to the staff.
        resources :judge_notes, only: :create
        resources :judge_marks, only: %i[create destroy]
        resources :judge_sheets, only: :show
        resource :infraction_document, only: :show
        resources :table_sheets, only: :show
        resources :deck_checks, only: %i[new create]
        resources :staff_messages, only: :create
        resources :infractions, only: %i[new create]
        resources :event_participants, except: %i[show edit] do
          resources :infractions, only: %i[index destroy]
        end
        resources :rounds, except: %i[new create edit] do
          member do
            get :print
            get :slips
          end
          resources :seatings, only: [] do
            patch :swap, on: :collection
          end
          resources :pods, only: [] do
            patch :extra_time, on: :member
            resources :results, only: %i[new create]
            resources :infractions, only: %i[new create]
          end
        end
        post :create_pickup_pod, on: :member
      end
    end

    constraints(Features.constraint(:circuits)) do
      resources :circuits, except: :destroy do
        patch :points, on: :member
        patch :split, on: :member
        patch :remove_event, on: :member
        # Add existing event (create) and Remove from circuit (destroy): the organizer's own events.
        resources :events, only: %i[create destroy], controller: "circuit_events"
        resources :tournaments, only: %i[new create]
        # The circuit's final (2026-12-17): Invite N, Take out a player (player_id), Put back.
        post "final/invitations", to: "circuit_finals#invite", as: :final_invitations
        post "final/removals", to: "circuit_finals#remove", as: :final_removals
        delete "final/removals/:player_id", to: "circuit_finals#put_back", as: :final_removal
      end
      # Another organizer's event asking to join a circuit open to requests: the owner approves or declines, the
      # event's organizer cancels (destroy).
      resources :circuit_requests, only: :destroy do
        member do
          patch :approve
          patch :decline
        end
      end
    end
  end

  resource :organizer_request, only: %i[show create], path: "organize"
  # Pages left open and links kept from before: the home page's old form, and the guide's earlier files.
  post "waitlist", to: redirect("/organize", status: 303)
  get "guides/organizer-guide-:guide-:number", constraints: { guide: /en|pt/, number: /[1-3]/ }, format: "pdf",
                                               to: redirect("/guides/organizer-guide-%{guide}-4.pdf", status: 302)
  get "commanders", to: "commanders#index", defaults: { format: :json }
  get "people", to: "people#index", defaults: { format: :json }

  root "pages#home"
end
