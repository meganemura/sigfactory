# frozen_string_literal: true

# A raise in a module is Kernel's where no text lends a module that has one. A
# sentence that reads as code (`include all the files`) counts as such a text,
# so this shop holds none (run_sentence_shop_cases.rb does). The block of
# class_methods is the module ClassMethods of its concern. A class that a gem's
# module is mixed into is asked in the booted app, whether or not a signature
# holds that module. The values are what Ruby 3.4 gives: nil from an ended Thread.
SHOP = {
  "write" => {
    "app/models/rs_plain.rb" => "module RsPlain\n  def rsplain(flag = false) = flag ? \"a\" : raise(ArgumentError, \"no such file\")\nend\n",
    "app/models/rs_scoped.rb" => "module RsScoped\n  extend ActiveSupport::Concern\n  class_methods do\n    def rsscoped(flag = false) = flag ? \"a\" : raise(\"x\")\n  end\nend\n",
    "app/models/rs_user.rb" => "class RsUser\n  include RsPlain\n  include RsScoped\n  def rsown(flag = false) = flag ? \"a\" : raise(\"x\")\nend\n",
    "app/models/rs_worker.rb" => "class RsWorker < Thread\n  def rsworker(flag = false) = flag ? \"a\" : raise(\"x\")\nend\n",
    "config/initializers/rs.rb" => "Rails.application.config.to_prepare { RsUser.include(Module.new) }\n"
  }
}.freeze
CASES = [
  ["RS1 a module", nil, "\"a\"", "RsPlain#rsplain"],
  ["RS2 a def of class_methods", nil, "\"a\"", "RsScoped::ClassMethods#rsscoped"],
  ["RS3 a class with a module of no name", nil, "\"a\"", "RsUser#rsown"],
  ["RS4 a child of Thread", nil, "nil", "RsWorker#rsworker"]
].freeze
