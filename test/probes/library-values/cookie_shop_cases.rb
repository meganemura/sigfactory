# frozen_string_literal: true
# A booted app: what a def that ends with a cookie's write gives. A jar
# changes the hash of options it is handed in place: it adds the path, the
# expiry, and the signed value, of classes the literal does not show.
# [name, nil, run-time value, target]
SHOP = { "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]],
         "config" => "Sigfactory.infer_types = true\n",
         "write" => { "app/controllers/crumbs_controller.rb" => <<~RUBY } }.freeze
  class CrumbsController < ActionController::Base
    def text
      cookies[:a] = "x"
    end

    def options
      cookies[:a] = { value: "x", domain: "y" }
    end

    def signed_options
      cookies.signed[:a] = { value: "x", domain: "y" }
    end

    def permanent_options
      cookies.permanent[:a] = { value: "x" }
    end

    def signed_permanent
      cookies.signed.permanent[:a] = { value: "x", domain: "y" }
    end

    def held
      given = { value: "x", domain: "y" }
      cookies.signed[:a] = given
      given
    end

    def number
      cookies.permanent[:a] = 7
    end

    def removed = cookies.delete(:a)

    def read = cookies[:a]

  end
RUBY
# The run-time values are what each action gives when a controller with a
# test request runs it in the shop, with a stand-in for the jar's own time.
CASES = [
  ["LV text", nil, "\"x\"", "CrumbsController#text"],
  ["LV options", nil, "{ value: \"x\", domain: \"y\", path: \"/\", same_site: :lax }", "CrumbsController#options"],
  ["LV signed_options", nil, "{ value: \"x\", domain: \"y\", path: \"/\", same_site: :lax }", "CrumbsController#signed_options"],
  ["LV permanent_options", nil, "{ value: \"x\", expires: Time.now, path: \"/\", same_site: :lax }", "CrumbsController#permanent_options"],
  ["LV signed_permanent", nil, "{ value: \"x\", domain: \"y\", expires: Time.now, path: \"/\", same_site: :lax }", "CrumbsController#signed_permanent"],
  ["LV held", nil, "{ value: \"x\", domain: \"y\", path: \"/\", same_site: :lax }", "CrumbsController#held"],
  ["LV number", nil, "7", "CrumbsController#number"],
  ["LV removed", nil, "nil", "CrumbsController#removed"],
  ["LV read", nil, "nil", "CrumbsController#read"]
].freeze
