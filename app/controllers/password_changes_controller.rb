class PasswordChangesController < ApplicationController
  before_action :authenticate_user!

  def edit
    @user = current_user
  end

  def update
    @user = current_user
    attributes = params.require(:user).permit(:current_password, :password, :password_confirmation)

    if attributes[:password].blank? || attributes[:password_confirmation].blank?
      @user.errors.add(:password, :blank) if attributes[:password].blank?
      @user.errors.add(:password_confirmation, :blank) if attributes[:password_confirmation].blank?
      render :edit, status: :unprocessable_content
    elsif @user.update_with_password(attributes)
      bypass_sign_in(@user)
      redirect_to account_settings_path, notice: "パスワードを変更しました。", status: :see_other
    else
      render :edit, status: :unprocessable_content
    end
  end
end
