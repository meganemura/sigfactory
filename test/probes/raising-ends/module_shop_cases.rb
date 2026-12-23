# frozen_string_literal: true

# A module's own method in a booted app, where an exit that raises gives no
# value unless a Thread, a Fiber, or an object with a raise of its own may
# hold the module: by a class of the app, by a class of Ruby's that a text
# opens, or through a module that does. A text that extends an object takes
# the types of the whole app, and one that hands a mixer a module it does not
# name takes the rule from every module, so test/raises_test.rb has those.
# The values are what Ruby 3.4 gives: nil from an ended Thread, and what the
# fiber yields from a Fiber. A delegator keeps no raise of Kernel's, and hands
# the call to its Thread; Rack::Files#fail returns a response.
# [name, nil, run-time value, target]
MODULES = %w[RmPlain RmThread RmFiber RmMixed RmOpened RmMade RmConcern RmDelegated RmLent RmHeld RmBoth RmEither RmBound RmMember].freeze
SHOP = {
  "write" => {
    **MODULES.to_h { |name| ["app/models/#{name.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase}.rb", "module #{name}\n  def #{name.downcase}(flag = false) = flag ? \"a\" : #{name == "RmMember" ? "raise" : "raise(\"x\")"}\nend\n"] },
    "app/models/rm_user.rb" => "class RmUser\n  include RmBoth\n  include RmEither\n  include RmFailed\n  include RmPlain\n  include RmBound\n  extend RmHeld\n  include RmTagged\nend\n",
    "app/models/rm_tagged.rb" => "module RmTagged\n  extend ActiveSupport::Concern\n  included { include RmLabel }\n  module ClassMethods\n    def tag(flag = false) = flag ? \"a\" : raise(\"x\")\n  end\n  def tagged(flag = false) = flag ? \"a\" : raise(\"x\")\nend\n",
    "app/models/rm_label.rb" => "module RmLabel\n  def label(flag = false) = flag ? \"a\" : raise(\"x\")\nend\n",
    "app/models/rm_worker.rb" => "class RmWorker < Thread\n  include RmThread\n  include RmBoth\nend\n",
    "app/models/rm_strand.rb" => "class RmStrand < Fiber\n  include RmFiber\nend\n",
    "app/models/rm_wrapped.rb" => "require \"delegate\"\nclass RmWrapped < SimpleDelegator\n  include RmDelegated\n  include RmEither\nend\n",
    "app/models/rm_hosted.rb" => "module RmHosted\n  extend ActiveSupport::Concern\n  included { include RmConcern }\nend\n",
    "app/models/rm_host.rb" => "class RmHost < Thread\n  include RmHosted\nend\n",
    "config/initializers/rm.rb" => "Rails.application.config.after_initialize do\n  Thread.include(RmMixed)\n  Thread.include(Module.new { include RmMade })\nend\n",
    "app/models/rm_refined.rb" => "module RmRefined\n  refine(Thread) { import_methods RmLent }\n  using self\n  def self.lent = Thread.new {}.tap(&:join).rmlent\nend\n",
    "app/models/rm_wrapper.rb" => "require \"delegate\"\nclass RmWrapper < SimpleDelegator\n  def direct(flag = false) = flag ? \"a\" : raise(\"x\")\nend\n",
    "app/models/rm_failing.rb" => "module RmFailing\n  def failing(flag = false) = flag ? \"a\" : fail(404, \"x\")\nend\n",
    "app/models/rm_failed.rb" => "module RmFailed\n  def failed(flag = false) = flag ? \"a\" : fail(404, \"x\")\nend\n",
    "app/models/rm_files.rb" => "require \"rack/files\"\nclass RmFiles < Rack::Files\n  include RmFailing\n  include RmFailed\n  def missing(flag = false) = flag ? \"a\" : fail(404, \"x\")\nend\n",
    "app/models/rm_row.rb" => "class RmRow < Struct.new(*%w[ra fa].zip(%w[ise il]).map { (_1 + _2).to_sym })\n  include RmMember\nend\n",
    "lib/late_bound.rb" => "class Thread\n  define_method(:rmbound, RmUser.new.method(:rmbound))\nend\n",
    "lib/late_thread.rb" => "class Thread\n  include RmOpened\nend\n"
  }
}.freeze
CASES = [
  ["RM1 a module in a class", nil, "\"a\"", "RmPlain#rmplain"],
  ["RM2 a module in a child of Thread", nil, "nil", "RmThread#rmthread"],
  ["RM3 a module in a child of Fiber", nil, "5", "RmFiber#rmfiber"],
  ["RM4 a module given to Thread", nil, "nil", "RmMixed#rmmixed"],
  ["RM5 Thread opened in a file that loads late", nil, "nil", "RmOpened#rmopened"],
  ["RM6 a module in one made in place", nil, "nil", "RmMade#rmmade"],
  ["RM7 a concern's block in a child of Thread", nil, "nil", "RmConcern#rmconcern"],
  ["RM8 a module in a delegator", nil, "nil", "RmDelegated#rmdelegated"],
  ["RM9 a module lent to a refinement", nil, "nil", "RmLent#rmlent"],
  ["RM10 a module extended on a class", nil, "\"a\"", "RmHeld#rmheld"],
  ["RM11 a concern's method", nil, "\"a\"", "RmTagged#tagged"],
  ["RM12 a concern's class method", nil, "\"a\"", "RmTagged::ClassMethods#tag"],
  ["RM13 a module a concern's block takes in", nil, "\"a\"", "RmLabel#label"],
  ["RM14 a child of a delegator", nil, "nil", "RmWrapper#direct"],
  ["RM15 a module in a library class with a fail of its own", nil, "[404, {}, []]", "RmFailing#failing"],
  ["RM16 a child of a library class with a fail of its own", nil, "[404, {}, []]", "RmFiles#missing"],
  ["RM17 a module in a class and in a child of Thread", nil, "nil", "RmBoth#rmboth"],
  ["RM18 a module in a class and in a delegator", nil, "nil", "RmEither#rmeither"],
  ["RM19 a module in a class and in that library class", nil, "[404, {}, []]", "RmFailed#failed"],
  ["RM20 a method of an object defined on Thread", nil, "nil", "RmBound#rmbound"],
  ["RM21 a module in a child of a Struct with a computed member", nil, "7", "RmMember#rmmember"]
].freeze
