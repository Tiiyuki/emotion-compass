class ConsultationActionsController < ApplicationController
  before_action :authenticate_user!
  before_action :load_consultation

  private

  def load_consultation
    @consultation = current_user.consultations.find(params[:consultation_id])
  end

  def with_current_turn
    @consultation.with_lock("FOR UPDATE NOWAIT") do
      latest = @consultation.messages.last
      return head :conflict unless @consultation.in_progress? && params[:turn] == (latest&.id || 0).to_s

      yield latest
    end
  rescue ActiveRecord::LockWaitTimeout
    head :conflict
  end

  def generate_question
    Llm::QuestionGenerator.new.call(@consultation)
  rescue Llm::OpenaiClient::Error
    flash[:alert] = "質問を生成できませんでした。時間をおいて再度お試しください。"
  end
end
