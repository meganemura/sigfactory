# frozen_string_literal: true

# GEM=<unpacked rails_param with a gemspec> ruby write_gem_cases.rb DIR: the
# rule on route keys of main, in an app that uses rails_param.
S = File.expand_path("../../test/fixture/shop", __dir__)
G = File.expand_path(ENV.fetch("GEM"))
lock = "PATH\n  remote: #{G}\n  specs:\n    rails_param (1.3.1)\n\n" + File.read("#{S}/Gemfile.lock")
lock = lock.sub(/^DEPENDENCIES\n(?:  [a-q].*\n)*/) { _1 + "  rails_param!\n" }.sub(/^CHECKSUMS\n(?:  [a-q].*\n)*/) { _1 + "  rails_param (1.3.1)\n" }
{ "m0_gem" => "nil", "m_param" => "param! :id, Integer" , "m_param_transform" => "param! :id, String, transform: :to_sym"}.each do |n, line|
  w = { "Gemfile" => File.read("#{S}/Gemfile") + "gem \"rails_param\", path: \"#{G}\"\n", "Gemfile.lock" => lock,
    "config/routes.rb" => "Rails.application.routes.draw do\n  resources :goods, only: :show\nend\n",
    "app/controllers/goods_controller.rb" => "class GoodsController < ActionController::Base\n  def show\n    #{line}\n    @seen = read_id\n    render plain: @seen.class.name\n  end\n\n  private\n\n  def read_id = params[:id]\nend\n" }
  File.write("#{ARGV.fetch(0)}/#{n}_shop_cases.rb", "SHOP = #{{ "write" => w, "insert" => [["config/application.rb", "require \"action_mailer/railtie\"", "require \"action_controller/railtie\"\n"]] }.inspect}.freeze\nCASES = [[#{n.inspect}, nil, \"1\", \"GoodsController#read_id\"]].freeze\n")
end
