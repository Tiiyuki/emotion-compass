class ConsultationsController < ApplicationController
  before_action :authenticate_user!

  def create
    consultation = current_user.with_lock do
      current_user.consultations.in_progress.first || current_user.consultations.create!
    end
    redirect_to consultation_path(consultation), status: :see_other
  end

  def show
    @consultation = current_user.consultations.find(params[:id])
    @messages = @consultation.messages.preload(coping_proposal: :coping_suggestions)
    @facts = @consultation.confirmed_facts.to_a
  end
end
