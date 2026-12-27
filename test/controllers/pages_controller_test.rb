require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest
  test "should get home" do
    get root_path
    assert_response :success
    assert_select "h1", "自分の機嫌は、自分でとれる。"
  end

  test "redirects to sign in when dashboard is requested while signed out" do
    get dashboard_path

    assert_redirected_to new_user_session_path
  end
end
