class AnswersController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      return head :conflict unless latest.nil? || latest.question?

      attributes = answer_attributes(latest)
      return head :unprocessable_content unless attributes

      @consultation.messages.create!(role: :user, message_type: :answer, **attributes)
      generate_question
      redirect_to @consultation, status: :see_other
    end
  end

  private

  def answer_attributes(latest)
    if params.key?(:choice)
      choice = params[:choice]
      return if params.key?(:content) || !choice.is_a?(String) || !latest&.choices&.include?(choice)

      { input_type: :choice, content: choice }
    elsif params[:content].is_a?(String) && params[:content].present? && !params[:content].include?("\0")
      { input_type: :free_text, content: params[:content].strip }
    end
  end
end
