# frozen_string_literal: true

# Save on a circuit's banner: POST saves, DELETE takes it off. The answer redraws the button.
class SavedCircuitsController < ApplicationController
  before_action :load_circuit

  def create
    current_user.saved_circuits.find_or_create_by!(circuit: @circuit)
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    nil # pressed twice in the same instant
  ensure
    answer(saved: true) unless performed?
  end

  def destroy
    current_user.saved_circuits.where(circuit: @circuit).delete_all
    answer(saved: false)
  end

  private

  def load_circuit
    @circuit = Circuit.find(params.expect(:circuit_id))
  end

  def answer(saved:)
    respond_to do |format|
      format.turbo_stream { render "saved_circuits/update", locals: { saved: saved } }
      format.html { redirect_back_or_to circuit_path(@circuit) }
    end
  end
end
