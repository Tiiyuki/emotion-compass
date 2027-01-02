class CopingResponsesController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      return head :conflict unless latest&.coping_proposal?

      proposal = latest.coping_proposal
      return head :conflict unless proposal.response_pending? && proposal.hypothesis.accepted?

      content = response_content(proposal)
      return head :unprocessable_content unless content

      proposal.update!(response: params[:response])
      @consultation.messages.create!(role: :user, message_type: :coping_response, input_type: :choice,
        coping_proposal: proposal, content: content)
      Llm::CopingGenerator.new.call(proposal.hypothesis) if proposal.response_another?
      redirect_to @consultation, status: :see_other
    end
  rescue Llm::OpenaiClient::Error
    redirect_to @consultation, status: :see_other, alert: "別の方法を生成できませんでした。元の候補から再度お試しください。"
  rescue ActiveRecord::RecordInvalid
    redirect_to @consultation, status: :see_other, alert: "回答を保存できませんでした。"
  end

  private

  def response_content(proposal)
    case params[:response]
    when "try"
      candidate = proposal.coping_suggestions.detect { |item| item.id.to_s == params[:candidate_id] }
      return unless candidate

      candidate.selected = true
      "試してみたい：#{candidate.title}"
    when "another"
      "別の方法がいい" unless params.key?(:candidate_id)
    when "defer"
      "今は考えたくない" unless params.key?(:candidate_id)
    end
  end
end
