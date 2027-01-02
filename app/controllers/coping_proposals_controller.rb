class CopingProposalsController < ConsultationActionsController
  def create
    with_current_turn do |latest|
      return head :conflict unless latest&.feedback? && latest.hypothesis.accepted?

      hypothesis = latest.hypothesis
      return head :conflict if hypothesis.coping_proposals.response_pending.exists?

      Llm::CopingGenerator.new.call(hypothesis)
      redirect_to @consultation, status: :see_other
    end
  rescue Llm::OpenaiClient::Error
    redirect_to @consultation, status: :see_other, alert: "対処方法を生成できませんでした。もう一度お試しください。"
  end
end
