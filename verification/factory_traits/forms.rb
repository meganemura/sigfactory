# frozen_string_literal: true

# Definitions made to get past the reading of single traits, one a form, each
# with the factories run first and the call. Run as random_definitions.rb.

require "factory_bot"
load "#{ENV.fetch("CHECKOUT")}/lib/sigfactory/reflect.rb" unless defined?(Sigfactory::Reflect)
FS = Sigfactory::Reflect::FactoryStrategies
def ins; r, w = IO.pipe; r.binmode; w.binmode; Process.wait(fork { ActiveRecord::Base.connection_handler.clear_all_connections!(:all) rescue nil; o = begin; yield; rescue Exception => e; "#{e.class} #{e.message[0,80]}"; end; w.write Marshal.dump(o); w.close; exit!(0) }); w.close; Marshal.load(r.read); end
ONE = "factory(:one, class: \"Customer\"%s) { name { \"A\" }; email { \"a348634860@example.com\" }; %s }\n"
FORMS = {
  "A: a global trait that names another, after another factory" => ["trait(:aa) { bb }\n" + ONE % ["", "trait(:bb) { name { \"b\" } }"] + "factory(:two, class: \"Customer\") { name { \"B\" }; trait(:bb) { skip_create } }", [[:two, :aa]], [:one, :aa]],
  "A2: the same where another trait skips the create" => ["trait(:aa) { bb }\n" + ONE % ["", "trait(:bb) { name { \"b\" } }; trait(:zz) { skip_create }"] + "factory(:two, class: \"Customer\") { name { \"B\" }; trait(:bb) { skip_create } }", [[:two, :aa]], [:one, :aa]],
  "B: a trait that saves on a factory that does not" => [ONE % ["", "skip_create; trait(:kept) { to_create(&:save!) }"], [], [:one]],
  "a child with another trait of the name" => [ONE % ["", "trait(:aa) { name { \"a\" } }"] + "factory(:two, parent: :one) { trait(:aa) { skip_create }; trait(:cc) { name { \"c\" } } }", [], [:two, :aa]],
  "a parent's trait, the child skips" => [ONE % ["", "trait(:aa) { name { \"a\" } }"] + "factory(:two, parent: :one) { skip_create; trait(:cc) { name { \"c\" } } }", [], [:two, :aa]],
  "a base trait that skips" => [ONE % [", traits: [:dd]", "trait(:dd) { skip_create }; trait(:aa) { name { \"a\" } }"], [], [:one, :aa]],
  "a base trait that skips, own to_create" => [ONE % [", traits: [:dd]", "to_create(&:save!); trait(:dd) { skip_create }; trait(:aa) { name { \"a\" } }; trait(:zz) { skip_create }"], [], [:one, :aa]],
  "a trait whose block counts its runs" => ["$n = 0\n" + ONE % ["", "trait(:aa) { $n += 1; skip_create if $n > 1 }; trait(:zz) { skip_create }"] + "factory(:two, parent: :one) { trait(:cc) { name { \"c\" } } }", [], [:two, :aa]],
  "an attribute that saves nothing" => [ONE % ["", "trait(:aa) { after(:build) { |x| x.define_singleton_method(:save!) { true } } }; trait(:zz) { skip_create }"], [], [:one, :aa]],
  "an instance hook in a trait: throws the save away" => [ONE % ["", "trait(:aa) { before(:create) { |x| def x.save!(*) = self } }; trait(:zz) { skip_create }"], [], [:one, :aa]],
  "a trait with an id" => [ONE % ["", "trait(:aa) { id { 100_003 } }; trait(:zz) { skip_create }"], [], [:one, :aa]],
  "a trait whose attribute's block is read after the save" => [ONE % ["", "trait(:aa) { transient { late { 1 } }; name { |x| \"n\" } }; trait(:zz) { skip_create }"], [], [:one, :aa]],
  "a trait added by a trait" => [ONE % ["", "trait(:aa) { trait(:bb) { skip_create }; bb }; trait(:bb) { name { \"b\" } }; trait(:zz) { skip_create }"], [], [:one, :aa]],
  "add_attribute by a trait's name" => [ONE % ["", "trait(:aa) { add_attribute(:name) { \"x\" } }; trait(:bb) { skip_create }"], [], [:one, :aa]],
  "a trait named by a string with a dash" => [ONE % ["", "trait(\"a-a\") { skip_create }; trait(:aa) { }"], [], [:one, :aa]],
  "a trait within instance_eval by send" => [ONE % ["", "trait(:aa) { send(:bb) }; trait(:bb) { skip_create }"], [], [:one, :aa]],
  "a trait by an association call" => [ONE % ["", "trait(:aa) { @definition.append_traits([:bb]) }; trait(:bb) { skip_create }"], [], [:one, :aa]],
  "initialize_with in another trait" => [ONE % ["", "trait(:aa) { name { \"a\" } }; trait(:bb) { initialize_with { Customer.first || new } }; trait(:zz) { skip_create }"], [], [:one, :aa]],
}
FORMS.each do |n, (t, first, call)|
  t = "FactoryBot.define do\n#{t}\nend"
  told = ins { eval(t, binding, __FILE__, __LINE__); f = FS.values; %w[factory_saved_traited factory_called_back_traited factory_unsaved_traited].flat_map { |k| f[k].select { _1["strategy"] == "create" && _1["names"].include?(":#{call[0]} ") }.map { |v| [k[8..-9], v["traits"].scan(/:(\w+)/).flatten.join(","), v["traits"] == "untyped"] } } }
  got = ins { eval(t, binding, __FILE__, __LINE__); first.each { FactoryBot.create(*_1) }; x = FactoryBot.create(*call); [x.persisted?, x.id.class.name] }
  hit = told.is_a?(Array) && told.find { |_, l, any| any || (call.drop(1).map(&:to_s) - l.split(",")).empty? }
  puts "#{hit && hit[0] == "saved" && got[0] != true ? "WRONG" : "ok   "} #{n}: #{hit&.first.inspect} got #{got} #{told.inspect[0, 130]}"
end
