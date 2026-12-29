class ConfirmedFactsController < ConsultationActionsController
  def create
    with_confirmation do |message|
      fact = ConfirmedFact.register_for(consultation: @consultation, content: message.content, message: message)
      return head :unprocessable_content unless fact.persisted?
    end
  end

  def update
    with_confirmation do |message|
      fact = @consultation.confirmed_facts.find(params[:id])
      return head :conflict unless params[:previous_id] == fact.message_id.to_s

      fact.correct_for!(consultation: @consultation, content: message.content, message: message)
    end
  end

  private

  def with_confirmation
    with_current_turn do
      return head :unprocessable_content unless params[:confirm] == "yes" && params[:message_id].is_a?(String)

      message = @consultation.messages.user.answer.find_by(id: params[:message_id])
      return head :unprocessable_content unless message && message.id.to_s == params[:message_id]
      return head :conflict if message.confirmed_facts.exists?

      yield message
      redirect_to @consultation, status: :see_other
    end
  end
end
