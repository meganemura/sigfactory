# A booted app of its own: a template calls a macro of the app again, with
# another symbol for the same method.
# [name, nil, run-time value, target]
SHOP = { "write" => {
  "app/models/memo5.rb" => "module Memo5\n  def mk5(name, kind, zed:)\n    define_method(:\"\#{name}\") do\n      send(kind)\n    end\n  end\nend\n",
  "app/models/k5.rb" => "class K5 < ApplicationRecord\n  self.table_name = \"customers\"\n  extend Memo5\n  def one_of = \"a\"\n  def two_of = 1\n  mk5 :body, :one_of, zed: :one\nend\n",
  "app/views/orders/_turn.html.erb" => "<% K5.mk5(:body5, :two_of, zed: :one) %>\n"
} }.freeze
CASES = [
  ["K5 a template runs the macro again", nil, "1", "K5#body"]
].freeze
