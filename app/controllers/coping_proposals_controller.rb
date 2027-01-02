class CopingProposalsController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      return head :conflict unless latest&.feedback? && latest.hypothesis.accepted?

      hypothesis = latest.hypothesis
      return head :conflict if hypothesis.coping_proposals.response_pending.exists?

      items = Llm::CopingGenerator.new.call(hypothesis)
      proposal = hypothesis.coping_proposals.build
      items.each { |item| proposal.coping_suggestions.build(item) }
      proposal.save!
      @consultation.messages.create!(role: :assistant, message_type: :coping_proposal, coping_proposal: proposal,
        content: "試せそうな方法はありますか？")
      redirect_to @consultation, status: :see_other
    end
  rescue Llm::OpenaiClient::Error
    redirect_to @consultation, status: :see_other, alert: "対処方法を生成できませんでした。もう一度お試しください。"
  end
end
