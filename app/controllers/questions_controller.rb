class QuestionsController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      return head :conflict unless latest.nil? || latest.answer? || latest.question?

      generate_question
      redirect_to @consultation, status: :see_other
    end
  end
end
