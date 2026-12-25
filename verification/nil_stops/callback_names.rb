# frozen_string_literal: true

# Whether Active Support takes a callback whose name ends in `?` or `!`: it writes the name into the middle of a def, so it raises SyntaxError. Run it in a bundle with Active Model.
require "active_support"; require "active_support/callbacks"; require "active_model"; 
%w[ship! ship? ship].each { |n|
 begin; k=Class.new { extend ActiveModel::Callbacks; define_model_callbacks n.to_sym }
 k.public_send("before_#{n}", Class.new { define_method("before_#{n}") { |r| puts "called before_#{n}" } }.new)
 k.new.run_callbacks(n.to_sym) {}; rescue Exception => e; puts "#{n} model: #{e.class}"; end
 begin; k=Class.new { include ActiveSupport::Callbacks; define_callbacks n.to_sym, scope: [:name, :kind] }
 k.set_callback(n.to_sym, :before, Class.new { define_method("#{n}_before") { |r| puts "called #{n}_before" } }.new)
 k.new.run_callbacks(n.to_sym) {}; rescue Exception => e; puts "#{n} plain: #{e.class}"; end }
