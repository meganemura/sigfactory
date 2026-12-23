# frozen_string_literal: true
# A name that every object answers runs its block on the collector or at
# once, so what the block gives is no value of respond_to. One form a file,
# since one may take the types of the whole app away.
# [name, nil, run-time value, target]
SHOP = { "write" => { "app/controllers/plates_controller.rb" => "class PlatesController < ActionController::Base\n  def eval_exec\n    respond_to do |format|\n      format.instance_exec { html { 5 }; \"t\" }\n    end\n  end\nend\n" } }.freeze
CASES = [["eval_exec", nil, "5", "PlatesController#eval_exec"]].freeze
