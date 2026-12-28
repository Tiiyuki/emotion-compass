class EmailChangesController < ApplicationController
  before_action :authenticate_user!

  def edit
    @user = current_user
    @new_email = ""
  end

  def update
    @user = current_user
    input = params.require(:user).permit(:email, :current_password)
    @new_email = input[:email]

    if @user.update_with_password(email: @new_email, current_password: input[:current_password])
      redirect_to account_settings_path, notice: "メールアドレスを変更しました。", status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  rescue ActiveRecord::RecordNotUnique
    @user.errors.add(:email, :taken)
    render :edit, status: :unprocessable_content
  end
end
