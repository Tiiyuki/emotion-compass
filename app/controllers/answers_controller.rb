class AnswersController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      return head :conflict unless latest&.question?
      return head :unprocessable_content unless params[:choice].is_a?(String) && latest.choices&.include?(params[:choice])

      @consultation.messages.create!(role: :user, message_type: :answer, input_type: :choice, content: params[:choice])
      generate_question
      redirect_to @consultation, status: :see_other
    end
  end
end
