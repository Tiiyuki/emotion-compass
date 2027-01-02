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
    @messages = @consultation.messages.to_a
    ActiveRecord::Associations::Preloader.new(
      records: @messages.select(&:coping_proposal?), associations: { coping_proposal: :coping_suggestions }
    ).call
    preload_latest(@messages.last) if @consultation.in_progress? && @messages.any?
    @facts = @consultation.confirmed_facts.select(:id, :message_id, :content).to_a
  end

  private

  def preload_latest(message)
    association = if message.hypothesis? || message.feedback?
      :hypothesis
    elsif message.coping_response? || message.coping_proposal?
      { coping_proposal: :hypothesis }
    end
    ActiveRecord::Associations::Preloader.new(records: [ message ], associations: association).call if association
  end
end
