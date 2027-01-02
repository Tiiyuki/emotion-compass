class CorrectionsController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      hypothesis = latest&.correctable_hypothesis
      return head :conflict unless hypothesis

      content = params[:correction]
      return head :unprocessable_content unless content.is_a?(String) && content.present? && !content.include?("\0")

      hypothesis.coping_proposals.response_pending.each { |proposal| proposal.update!(response: :invalidated) }
      @consultation.messages.create!(role: :user, message_type: :correction, input_type: :free_text,
        hypothesis: hypothesis, content: content.strip)
      redirect_to @consultation, status: :see_other
    end
  end
end
