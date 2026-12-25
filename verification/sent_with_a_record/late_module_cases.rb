# frozen_string_literal: true

# Devise's line in a booted Shop where a gem's module reaches the record: a method_missing ahead of Rails' own, and modules that
# code mixes in after the boot. One form a shop (ONLY). Each form that ends in 7 lets the record stand for a text (`to_str`), so
# the line runs its name as code. The frame of the app and the stand-in for Devise are those of line_shop_cases.rb.
form = ENV.fetch("ONLY", "right")
head, tail = File.read(File.join(__dir__, "line_shop_cases.rb")).split(/^FORMS = \{$/)

shortcut = "module Roles\n  def self.shortcuts = true\n  def method_missing(method, *args, &block)\n    if method.to_s.match(/^is_(\\w+)[?]$/)\n      return $1 == \"admin\"\n    end if Roles.shortcuts\n    super\n  end\nend\n"
wide = "module Wide\n  def method_missing(method, ...) = method == :to_str ? self.name : super\n  def respond_to_missing?(method, all = false) = method == :to_str || super\nend\n"
calm = "module Wide\n  def breadth = 1\nend\n"
deep = "module Deep\n  def to_str = name\nend\n"
# The gem's files beside Devise's own; lib/roles.rb is what the app requires.
KITS = Hash.new({ "lib/roles.rb" => shortcut + wide }).merge(
  "right" => { "lib/roles.rb" => shortcut + calm }, "right_deep" => { "lib/roles.rb" => shortcut + calm + "module Deep\n  def depth = 2\nend\n" },
  "right_own" => { "lib/roles.rb" => shortcut },
  "right_made" => { "lib/roles.rb" => shortcut + calm }, "made_below" => { "lib/roles.rb" => shortcut + calm }, "made_through_labor" => { "lib/roles.rb" => shortcut + calm },
  "apart_defined" => { "lib/roles.rb" => shortcut + calm }, "apart_opened" => { "lib/roles.rb" => shortcut + calm }, "apart_text" => { "lib/roles.rb" => shortcut + calm },
  "apart_sent" => { "lib/roles.rb" => shortcut + calm }, "apart_alias" => { "lib/roles.rb" => shortcut + "module Wide\n  def breadth = name\nend\n" },
  "apart_deep" => { "lib/roles.rb" => shortcut + calm + deep }, "apart_prepended" => { "lib/roles.rb" => shortcut + calm + deep },
  "same_name" => { "lib/roles.rb" => "#{shortcut}module Kit\n  autoload :Wide, \"kit/wide\"\nend\n", "lib/kit/wide.rb" => "module Kit\n#{wide}end\n" },
  "same_name_spec" => { "lib/roles.rb" => "#{shortcut}module Kit\n  autoload :Wide, \"kit/wide\"\nend\n", "lib/kit/wide.rb" => "module Kit\n#{wide}end\n" },
  "lazy" => { "lib/roles.rb" => "#{shortcut}module Kit\n  autoload :Wide, \"kit/wide\"\nend\n", "lib/kit/wide.rb" => "module Kit\n#{wide}end\n" },
  "gem_macro" => { "lib/roles.rb" => "#{shortcut}#{wide}module Kit\n  def self.widen(on) = on.include(Wide)\nend\n" },
  "gem_opens" => { "lib/roles.rb" => "#{shortcut}module Wide\n  def self.open! = define_method(:to_str) { name }\nend\n" },
  "gem_hook" => { "lib/roles.rb" => "#{shortcut}module Wide\n  def self.included(on) = on.define_method(:to_str) { name }\nend\n" },
  "gem_hook_deep" => { "lib/roles.rb" => "#{shortcut}#{deep}module Wide\n  extend ActiveSupport::Concern\n  included { include Deep }\nend\n" },
  "gem_hook_base" => { "lib/roles.rb" => "#{shortcut}module Hooks\n  def included(on) = on.define_method(:to_str) { name }\nend\nmodule Wide\n  extend Hooks\nend\n" },
  "behind" => { "lib/roles.rb" => "#{shortcut}#{wide.gsub("== :to_str", "== :to_str && Customer === self")}Object.include(Wide)\n" },
  "own_hook_defines" => { "lib/roles.rb" => shortcut }, "own_hook_def" => { "lib/roles.rb" => shortcut }, "own_hook_self" => { "lib/roles.rb" => shortcut }, "own_hook_macro" => { "lib/roles.rb" => shortcut }, "own_hook_attribute" => { "lib/roles.rb" => shortcut }
)
eval(head.sub('"devise_stand_in"', "\"devise_late_#{ENV["PLAIN"]}#{form}_#{KITS[form].sum { |_, text| text.sum }}\"").sub("GEM.each do", "GEM.merge(KITS[form]).each do"), binding, __FILE__)
app = binding.local_variable_get(:app)
runs = binding.local_variable_get(:runs)
made = binding.local_variable_get(:made)
greets = "Customer#greeting"

late = lambda do |customer, go = "Customer.widen; #{runs}", more: {}, value: "7"|
  files = app.(customer:, more:)
  # Without Roles the older rule reads the record too (PLAIN=1).
  roles = ENV["PLAIN"] ? "" : "  include Roles\n"
  files["app/models/customer.rb"] = "require \"roles\"\n#{files["app/models/customer.rb"].sub("  include Devise::", "#{roles}  include Devise::")}"
  [files, go, value, greets]
end
calls = "Customer.widen; #{made}$given = c.greeting"
widen = "  def self.widen = include(Wide)\n"
broad = ->(body) { { "app/models/broad.rb" => "module Broad\n  extend ActiveSupport::Concern\n#{body}end\n", "app/models/shelf.rb" => "class Shelf\n  include Broad\n  def name = \"\"\nend\n" } }
own = ->(body) { late.("  def self.widen = include(Broad)\n", more: broad.(body)) }

FORMS = {
  # Controls: the module that comes late adds methods and nothing else.
  "right" => late.(widen, calls, value: "\"Dear customer\""),
  "right_deep" => late.("  def self.widen\n    Wide.include(Deep)\n    include(Wide)\n  end\n", calls, value: "\"Dear customer\""),
  "right_own" => late.("  def self.widen = include(Broad)\n", calls, value: "\"Dear customer\"", more: broad.("  included { scope :broad, -> { all } if respond_to?(:scope) }\n  def breadth = 1\n")),
  # The app changes the gem's calm module before it mixes it in.
  "apart_defined" => late.("  def self.widen\n    Wide.define_method(:to_str) { name }\n    include(Wide)\n  end\n"),
  "apart_opened" => late.("  def self.widen\n    Wide.module_eval { def to_str = name }\n    include(Wide)\n  end\n"),
  "apart_text" => late.("  def self.widen\n    Wide.module_eval(\"def to_str = name\")\n    include(Wide)\n  end\n"),
  "apart_sent" => late.("  def self.widen\n    Wide.send(:attr_reader, :to_str)\n    include(Wide)\n  end\n  after_initialize { @to_str = name }\n"),
  "apart_alias" => late.("  def self.widen\n    Wide.alias_method(:to_str, :breadth)\n    include(Wide)\n  end\n"),
  "apart_deep" => late.("  def self.widen\n    Wide.include(Deep)\n    include(Wide)\n  end\n"),
  "apart_prepended" => late.("  def self.widen\n    Wide.prepend(Deep)\n    include(Wide)\n  end\n"),
  # A gem's module that is not loaded at the boot, beside one of the app's with its last name.
  "lazy" => late.("  def self.widen = include(Kit::Wide)\n"),
  "same_name" => late.("  def self.widen = include(Kit::Wide)\n", more: { "app/models/shelves/wide.rb" => "module Shelves\n  module Wide\n    extend ActiveSupport::Concern\n    included { def shelf = 1 }\n  end\nend\n" }),
  "same_name_spec" => late.("  def self.widen = include(Kit::Wide)\n", more: { "spec/support/wide.rb" => "module Support\n  module Wide\n    def shelf = 1\n  end\nend\n" }),
  # The gem's own code does it.
  "gem_macro" => late.("  def self.widen = Kit.widen(self)\n"),
  "gem_opens" => late.("  def self.widen\n    Wide.open!\n    include(Wide)\n  end\n"),
  "gem_hook" => late.(widen), "gem_hook_deep" => late.(widen), "gem_hook_base" => late.(widen),
  "behind" => late.("", runs),
  # A concern of the app's own whose hook defines, and which another class holds at the boot.
  "own_hook_defines" => own.("  included { define_method(:to_str) { name } }\n"),
  "own_hook_def" => own.("  included do\n    def to_str = name\n  end\n"),
  "own_hook_self" => late.("  def self.widen = include(Broad)\n", more: broad.("").merge("app/models/broad.rb" => "module Broad\n  def self.included(on)\n    on.define_method(:to_str) { name }\n  end\nend\n")),
  "own_hook_macro" => late.("  def self.widen = include(Broad)\n  def coded = name\n", more: broad.("  included { alias_method :to_str, :coded if method_defined?(:coded) }\n")),
  "own_hook_attribute" => late.("  def self.widen = include(Broad)\n", more: { "app/models/broad.rb" => "module Broad\n  extend ActiveSupport::Concern\n  included { attribute :to_str, :string, default: \"class ::Customer; def greeting = 7; end\" }\nend\n", "app/models/order.rb" => nil }.compact),
  # Another place, or another spelling, mixes the gem's module in.
  "initializer" => late.("", "Widen.go; #{runs}", more: { "config/initializers/widen.rb" => "module Widen\n  def self.go = Customer.include(Wide)\nend\n" }),
  "rake" => late.("", "Customer.include(Wide); #{runs}", more: { "lib/tasks/widen.rake" => "task widen: :environment do\n  Customer.include(Wide)\nend\n" }),
  "script" => late.("", "Customer.include(Wide); #{runs}", more: { "bin/widen" => "#!/usr/bin/env ruby\nrequire_relative \"../config/environment\"\nCustomer.include(Wide)\n" }),
  "vendored" => late.("  def self.widen = Carried.widen\n", more: { "vendor/carried/lib/carried.rb" => "module Carried\n  def self.widen = Customer.include(Wide)\nend\n", "config/initializers/carried.rb" => "require Rails.root.join(\"vendor/carried/lib/carried\")\n" }),
  "sent" => late.("  def self.widen = send(:include, Wide)\n"),
  "mapped" => late.("  def self.widen = [Wide].each(&method(:include))\n"),
  "singleton" => late.("  def widened\n    singleton_class.include(Wide)\n    self\n  end\n", runs.sub("c.notify", "c.widened.notify")),
  "extended_by" => late.("  def widened = Wide.send(:extend_object, self)\n", runs.sub("c.notify", "c.widened.notify")),
  "copied" => late.("  def self.widen = include(Wide.dup)\n"),
  "looked_up" => late.("  def self.widen = include(const_get(:Wide))\n"),
  "opened" => late.("  def self.widen\n    singleton_class.class_eval { }\n    class_eval { include Wide }\n  end\n"),
  "prepended" => late.("  def self.widen = prepend(Wide)\n"),
  "loaded_hook" => late.("", "Customer; Widen.go; #{runs}", more: { "app/models/widen.rb" => "module Widen\n  def self.go = ActiveSupport.on_load(:active_record) { include ::Wide }\nend\n" }),
  "parent" => late.("", "ApplicationRecord.widen; #{runs}", more: { "app/models/application_record.rb" => nil }.compact).then { |files, *rest| [files.merge("app/models/widen.rb" => "module Widen\n  def self.go = ApplicationRecord.include(::Wide)\nend\n"), rest[0].sub("ApplicationRecord.widen", "Customer; Widen.go"), *rest[1..]] },
  # A module with no name goes into a class beside the records, or into one below them.
  "right_made" => late.("", "Labor.widen; #{made}$given = c.greeting", value: "\"Dear customer\"", more: { "app/models/labor.rb" => "class Labor\n  RETRY = Class.new(Module) { def initialize(limit:) = super() { define_method(:limit) { limit } } }\n  include RETRY.new(limit: 6)\n  def self.widen = include(RETRY.new(limit: 7))\nend\n" }),
  "made_below" => late.("", "Vip.widen; #{runs.sub("Customer.create!", "Vip.create!")}", more: { "app/models/vip.rb" => "class Vip < Customer\n  def self.widen = Vip.include(Module.new { def to_str = name })\nend\n" }),
  "made_hook" => late.("", "Labor.widen; #{runs}", more: { "app/models/labor.rb" => "class Labor\n  RETRY = Class.new(Module) { def included(_) = Customer.include(Wide) }\n  def self.widen = Labor.include(RETRY.new)\nend\n" }),
  "made_through_labor" => late.("  def self.widen = include(Labor)\n", more: { "app/models/labor.rb" => "module Labor\n  def self.widen = Labor.include(Module.new { def to_str = name })\nend\n" }).then { |files, go, *rest| [files, "Labor.widen; #{go}", *rest] },
  # The method that mixes in is taken as an object.
  "bound" => late.("  def self.widen = Module.instance_method(:include).bind_call(Customer, Wide)\n"),
  "bound_each" => late.("  def widened\n    [self].each(&Wide.method(:extend_object).unbind.bind(Wide))\n    self\n  end\n", runs.sub("c.notify", "c.widened.notify")),
}.freeze
eval(tail[/^form = ENV.*/m], binding, __FILE__)
