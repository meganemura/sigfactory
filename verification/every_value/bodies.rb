# frozen_string_literal: true

# Which bodies answer `x.N` for an x that nothing says anything of, in a
# booted app: each definition of N, and each class whose objects have none
# and answer by method_missing.
#
#   bin/rails runner bodies.rb
Rails.application.eager_load!
NAMES = %i[! != equal? is_a? kind_of? instance_of? nil? present? blank? in? == === to_s hash eql? frozen? respond_to?].freeze
IM = Module.instance_method(:instance_method)
NAME = Module.instance_method(:name)
modules = ObjectSpace.each_object(Module).to_a
puts "#{modules.size} modules"
label = lambda do |mod|
  NAME.bind_call(mod) || (mod.singleton_class? ? "a singleton of #{NAME.bind_call(mod.attached_object) || mod.attached_object.class}" : "(no name)")
rescue StandardError
  "(no name)"
end
method_of = lambda do |mod, name|
  IM.bind_call(mod, name)
rescue NameError
  nil
end
NAMES.each do |name|
  own = modules.filter_map { |mod| (found = method_of.(mod, name)) && found.owner.equal?(mod) && [label.(mod), found.source_location&.join(":")&.sub(%r{.*/gems/}, ""), found.name] }
  silent = modules.grep(Class).select { |mod| !mod.singleton_class? && method_of.(mod, name).nil? }
  puts "#{name}: #{own.size} bodies: #{own.first(ENV.fetch("SHOW", "14").to_i).map { |who, at, _| "#{who} #{at}" }.join(" | ")}"
  puts "  none in #{silent.size}: #{silent.map { |mod| "#{label.(mod)}#{" (missing)" if method_of.(mod, :method_missing) && !method_of.(mod, :method_missing).owner.equal?(BasicObject)}#{" with Kernel" if mod.ancestors.include?(Kernel)}" }.uniq.first(20).join(", ")}" unless silent.empty?
end
