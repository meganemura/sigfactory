# frozen_string_literal: true

# ruby ask.rb: which forms RequestWrites counts, as a callback of a controller.
require "set"
require File.join(ENV.fetch("SIGFACTORY", File.expand_path("../..", __dir__)), "lib/sigfactory/request_writes")
require_relative "forms"
FORMS.each do |n, t|
  body = t.lines.map { "    #{_1.chomp}\n" }.join
  text = "class OrdersController < ApplicationController\n  before_action :prepare\n  def show\n    Desk.new.weigh(params[:order][:placed_on])\n    render plain: \"x\"\n  end\n\n  private\n\n  def prepare\n#{body}    nil\n  end\nend\n"
  puts "#{n.ljust(26)} #{Sigfactory::RequestWrites.places({ "app/controllers/orders_controller.rb" => text }, Set["order", "placed_on"]).inspect[0,120]}"
end
