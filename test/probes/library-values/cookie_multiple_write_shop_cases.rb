# frozen_string_literal: true
# A booted app that puts another object in place of the request's cookie jar.
# [name, nil, run-time value, target]
SHOP = { "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]],
         "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/controllers/crumbs_controller.rb" => <<~RUBY } }.freeze
  class CrumbsController < ActionController::Base
    def swap
      (request.cookie_jar, _other = { a: 1 }, 1)
    end

    def jar = cookies
  end
RUBY
CASES = [["LV jar multiple write", nil, "{ a: 1 }", "CrumbsController#jar"]].freeze
