class FeedbacksController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      return head :conflict unless latest&.hypothesis? && latest.hypothesis.pending?

      label = Hypothesis::RATINGS[params[:rating]]
      return head :unprocessable_content unless label

      hypothesis = latest.hypothesis
      hypothesis.update!(feedback: params[:rating])
      @consultation.messages.create!(role: :user, message_type: :feedback, input_type: :choice,
        hypothesis: hypothesis, content: label)
      redirect_to @consultation, status: :see_other
    end
  end
end
