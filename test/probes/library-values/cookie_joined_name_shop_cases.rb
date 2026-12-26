# frozen_string_literal: true
# A booted app that puts another object in place of the request's cookie jar.
# [name, nil, run-time value, target]
SHOP = { "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]],
         "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/controllers/crumbs_controller.rb" => <<~RUBY } }.freeze
  class CrumbsController < ActionController::Base
    def swap
      request.env["action_dispatch" ".cookies"] = { a: 1 }
    end

    def jar = cookies
  end
RUBY
CASES = [["LV jar joined name", nil, "{ a: 1 }", "CrumbsController#jar"]].freeze
