require "rails_helper"
require "fileutils"

RSpec.describe "Consultation history", type: :system do
  before do
    driven_by :selenium, using: :headless_chrome, screen_size: screen_size do |options|
      options.binary = ENV["CHROME_BIN"] if ENV["CHROME_BIN"]
      options.add_argument("--no-sandbox")
      options.add_argument("--disable-dev-shm-usage")
    end
  end

  { desktop: [ 1280, 900 ], mobile: [ 390, 844 ] }.each do |device, dimensions|
    context "on #{device}" do
      let(:screen_size) { dimensions }

      it "shows the consultation history in order when resuming" do
        page.driver.browser.manage.window.resize_to(*screen_size)
        user = create(:user)
        consultation = create(:consultation, user: user)
        create(:message, :from_ai, consultation: consultation, content: "最初の質問")
        create(:message, :from_user, consultation: consultation, content: "最初の回答")
        create(:message, :from_ai, consultation: consultation, content: "次の質問")
        visit new_user_session_path
        fill_in "メールアドレス", with: user.email
        fill_in "パスワード", with: user.password
        click_button "ログイン"
        expect(page).to have_current_path(dashboard_path)
        click_button "相談を始める"
        expect(page).to have_current_path(consultation_path(consultation))
        expect(page).to have_content("相談中")
        expect(page).to have_content("最初の質問")
        expect(page).to have_content("最初の回答")
        expect(page).to have_content("次の質問")
        expect(page.body.index("最初の質問")).to be < page.body.index("最初の回答")
        expect(page.body.index("最初の回答")).to be < page.body.index("次の質問")
        capture("b08_history_#{device}", screen_size.first)
      end

      it "shows an empty history and ended state" do
        page.driver.browser.manage.window.resize_to(*screen_size)
        user = create(:user)
        consultation = create(:consultation, :ended, user: user, ended_at: Time.current)
        visit new_user_session_path
        fill_in "メールアドレス", with: user.email
        fill_in "パスワード", with: user.password
        click_button "ログイン"
        expect(page).to have_current_path(dashboard_path)
        visit consultation_path(consultation)
        expect(page).to have_content("相談終了")
        expect(page).to have_content("この相談にはまだメッセージがありません。")
        capture("b08_empty_ended_#{device}", screen_size.first)
      end
    end
  end

  def capture(name, width)
    expect(page.evaluate_script("window.innerWidth")).to eq(width)
    expect(page.evaluate_script("document.documentElement.scrollWidth <= document.documentElement.clientWidth")).to be(true)
    directory = Rails.root.join("tmp/screenshots/visual_checks")
    FileUtils.mkdir_p(directory)
    run_id = ENV.fetch("VISUAL_CHECK_RUN", "b08")
    page.save_screenshot(directory.join("#{run_id}_#{name}.png").to_s)
  end
end
