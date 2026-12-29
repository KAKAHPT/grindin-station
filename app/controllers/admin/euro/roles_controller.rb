# frozen_string_literal: true

module Admin
  module Euro
    # /admin/euro/roles: who has which role; give one to an account (its e-mail or @handle), take one away.
    class RolesController < BaseController
      rate_limit to: 20, within: 10.minutes, only: :create, by: -> { Current.user&.id || request.remote_ip },
                 with: -> { redirect_to admin_euro_roles_path, alert: t("admin.euro.roles.too_many") }

      before_action :load_roles, only: %i[index create]

      def index; end

      def create
        answers = params.expect(role: %i[account account_id role country region parent_id])
        user = ::Euro::Roles::FindAccount.call(answers[:account], id: answers[:account_id])
        return refused([t("admin.euro.roles.no_account")]) unless user

        give(user, answers)
      end

      def destroy
        role = ::Euro::Role.active.find(params.expect(:id))
        result = ::Euro::Roles::Remove.call(by: Current.user, role: role)
        return redirect_to admin_euro_roles_path, alert: t("admin.euro.roles.#{result}") unless result == true

        redirect_to admin_euro_roles_path, notice: t("admin.euro.roles.removed", name: role.user.name)
      end

      private

      def load_roles
        @roles = ::Euro::Role.listed(::Euro::Role.active)
        @country_tos = @roles.select(&:country_to?)
      end

      def give(user, answers)
        ::Euro::Roles::Give.call(by: Current.user, user: user, role: answers[:role], **place(answers))
        redirect_to admin_euro_roles_path, notice: t("admin.euro.roles.given", name: user.name)
      rescue ActiveRecord::RecordInvalid => e
        refused(e.record.errors.full_messages)
      end

      def place(answers)
        { country: answers[:country], region: answers[:region],
          parent: @country_tos.find { |role| role.id == answers[:parent_id] } }
      end

      def refused(errors)
        @errors = errors
        render :index, status: :unprocessable_content
      end
    end
  end
end
