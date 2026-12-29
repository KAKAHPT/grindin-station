# frozen_string_literal: true

module Eurostaff
  # /eurostaff/team: the Final TO (and site admins) see everyone and add country and regional TOs; a country TO sees
  # and adds the regional TOs of their own country. A regional TO has no team. The Final role is only given on
  # Admin Euro. The Organization page's links open the add form filled in (`member[...]` in the address).
  class TeamController < BaseController
    # The add form answers whether an e-mail has an account: a few tries are plenty for honest use.
    rate_limit to: 20, within: 10.minutes, only: :create, by: -> { Current.user&.id || request.remote_ip },
               with: -> { redirect_to eurostaff_team_path, alert: t("admin.euro.roles.too_many") }

    before_action :require_team
    before_action :load_team, only: %i[index create]

    def index; end

    def create
      answers = params.expect(member: %i[account account_id role country region parent_id])
      place = place_for(answers) or return not_found
      user = Euro::Roles::FindAccount.call(answers[:account], id: answers[:account_id])
      return refused([t("admin.euro.roles.no_account")]) unless user

      give(user, place)
    end

    def destroy
      role = Euro::Role.active.find(params.expect(:id))
      return not_found unless access.can?(:remove_role, role)

      remove(role)
    end

    private

    def require_team = (not_found unless access.final? || access.country_to?)

    def load_team
      @roles = Euro::Role.listed(access.final? ? Euro::Role.active : access.role.regionals.active)
      @country_tos = access.final? ? @roles.select(&:country_to?) : []
    end

    # What the viewer may give: whoever manages roles picks a country TO or a regional TO under one; a country TO
    # only ever adds a regional TO under themselves, whatever the form sent. nil = not allowed.
    def place_for(answers)
      if access.can?(:manage_roles)
        managed_place(answers)
      elsif access.country_to? && access.can?(:add_regional)
        { role: "regional_to", region: answers[:region], parent: access.role }
      end
    end

    def managed_place(answers)
      case answers[:role]
      when "country_to" then { role: "country_to", country: answers[:country] }
      when "regional_to"
        { role: "regional_to", region: answers[:region],
          parent: Euro::Role.active.country_tos.find_by(id: answers[:parent_id]) }
      end
    end

    def remove(role)
      result = Euro::Roles::Remove.call(by: Current.user, role: role)
      return redirect_to back_path, alert: t("admin.euro.roles.#{result}") unless result == true

      redirect_to back_path, notice: t("admin.euro.roles.removed", name: role.user.name)
    end

    # Give and Remove are also on the Organization page, which they then come back to.
    def from_tree? = params[:from] == "organization"
    def back_path = from_tree? ? eurostaff_organization_path : eurostaff_team_path

    def give(user, place)
      Euro::Roles::Give.call(by: Current.user, user: user, **place)
      redirect_to back_path, notice: t("admin.euro.roles.given", name: user.name)
    rescue ActiveRecord::RecordInvalid => e
      refused(e.record.errors.full_messages)
    end

    def refused(errors)
      @errors = errors
      return render :index, status: :unprocessable_content unless from_tree?

      @organization = OrganizationController.tree(access)
      render "eurostaff/organization/show", status: :unprocessable_content
    end
  end
end
