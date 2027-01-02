class CorrectionsController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      return head :conflict unless latest&.feedback?

      content = params[:correction]
      return head :unprocessable_content unless content.is_a?(String) && content.present? && !content.include?("\0")

      @consultation.messages.create!(role: :user, message_type: :correction, input_type: :free_text,
        hypothesis: latest.hypothesis, content: content.strip)
      redirect_to @consultation, status: :see_other
    end
  end
end
