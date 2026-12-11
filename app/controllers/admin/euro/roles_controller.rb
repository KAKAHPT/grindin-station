# frozen_string_literal: true

module Admin
  module Euro
    # /admin/euro/roles: who has which role; give one to an account (its e-mail or @handle), take one away.
    class RolesController < BaseController
      before_action :load_roles, only: %i[index create]

      def index; end

      def create
        answers = params.expect(role: %i[account role country region parent_id])
        user = account(answers[:account])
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
        @roles =
          ::Euro::Role.active.includes(:user, :event_organizer, parent: :user)
            .sort_by { |role| [::Euro::Role::ROLES.index(role.role), role.country.to_s, role.user.name] }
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

      # A full e-mail address or a handle (with or without the @).
      def account(text)
        text = text.to_s.strip.downcase
        return if text.empty?
        return User.find_by(handle: text.delete_prefix("@")) if text.start_with?("@") || text.exclude?("@")

        User.find_by(email_address: text)
      end

      def refused(errors)
        @errors = errors
        render :index, status: :unprocessable_content
      end
    end
  end
end
