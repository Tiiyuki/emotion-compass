require "test_helper"

class PagesControllerTest < ActionDispatch::IntegrationTest
  test "should get home" do
    get root_path
    assert_response :success
    assert_select "h1", "自分の機嫌は、自分でとれる。"
  end

  test "should get dashboard" do
    get dashboard_path
    assert_response :success
    assert_select "h1", "今、どんなことに悩んでいますか？"
  end
end
