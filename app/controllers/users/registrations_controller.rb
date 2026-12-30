class Users::RegistrationsController < Devise::RegistrationsController
  def destroy
    unless params[:confirm] == "1" && current_user.withdraw(params[:current_password])
      flash.now[:alert] = "削除内容の確認と現在のパスワードが必要です。入力を確認してください。"
      return render "account_settings/withdrawal", status: :unprocessable_content
    end

    sign_out(:user)
    redirect_to root_path, notice: "退会しました。", status: :see_other
  rescue ActiveRecord::RecordNotDestroyed, ActiveRecord::StatementInvalid
    flash.now[:alert] = "退会処理に失敗しました。時間をおいて再度お試しください。"
    render "account_settings/withdrawal", status: :unprocessable_content
  end

  protected

    def after_sign_up_path_for(_resource)
      dashboard_path
    end
end
