class EndingsController < ConsultationActionsController
  def create
    return head :unprocessable_content unless params[:confirm] == "yes"

    with_current_turn do
      @consultation.update!(status: :ended, ended_at: Time.current)
      redirect_to dashboard_path, status: :see_other, notice: "相談を終了しました。"
    end
  end
end
