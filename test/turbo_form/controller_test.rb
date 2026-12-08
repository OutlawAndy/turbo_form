require 'test_helper'

class TurboForm::ControllerTest < ActiveSupport::TestCase
  test 'a controller without the params method a trigger assigns says which to define' do
    controller = Class.new(ActionController::Base) { def self.name = 'ThingsController' }.new

    error = assert_raises(NoMethodError) { controller.send(:turbo_form_resource_params) }

    assert_match 'Define ThingsController#thing_params', error.message
  end
end
