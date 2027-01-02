class CopingResponsesController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      return head :conflict unless latest&.coping_proposal?

      proposal = latest.coping_proposal
      return head :conflict unless proposal.response_pending? && proposal.hypothesis.accepted?

      candidate = proposal.coping_suggestions.detect { |item| item.id.to_s == params[:candidate_id] }
      return head :unprocessable_content unless candidate && params[:response] == "try"

      candidate.selected = true
      proposal.update!(response: :try)
      @consultation.messages.create!(role: :user, message_type: :coping_response, input_type: :choice,
        coping_proposal: proposal, content: "試してみたい：#{candidate.title}")
      redirect_to @consultation, status: :see_other
    end
  rescue ActiveRecord::RecordInvalid
    redirect_to @consultation, status: :see_other, alert: "回答を保存できませんでした。"
  end
end
