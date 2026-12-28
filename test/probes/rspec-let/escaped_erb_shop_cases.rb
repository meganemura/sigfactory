# frozen_string_literal: true

# ERB emits a literal opener and runs the next tag on the example.
SHOP = {
  "config" => ["Sigfactory.check_tests = true"],
  "write" => {
    "app/views/orders/status.html.erb" => "<%% <% define_singleton_method(:status) { 17 } %>",
    "app/views/orders/indirect.html.erb" => "<% send(:define_singleton_method, :label) { 17 } %>",
    "app/views/orders/direct.html.erb" => "<% def self.code = 17 %>",
    "app/views/orders/prose.html.erb" => "Did you receive it?",
    "app/views/orders/constructor.html.erb" => "<% def Parcel.new = 17 %>",
    "app/models/parcel.rb" => "class Parcel\n  def self.override = send(:define_singleton_method, :new) { 17 }\nend\n",
    "app/models/state_override.rb" => "module StateOverride\n  def status = 17\nend\n",
    "app/models/indirect_override.rb" => <<~RUBY,
      module IndirectOverride
        def self.replace_subject(group) = group.subject(:count) { 17 }
        def self.replace(group) = group.let(:count) { 17 }
        def self.install(copy) = copy.class.let(:count) { 17 }
        CHANGE = ->(x) { x.extend Enumerable }
        MORE = proc { |x| class << x; include Enumerable; end }
        def install_reader = Module.instance_method(:attr_reader).bind_call(singleton_class, :count)
        def install_count = :attr_reader.to_proc.call(singleton_class, :count)
        def change_status
          singleton_class.method(:attr_reader).call(:status)
          @status = 17
        end
        def change_count = extend Enumerable
      end
    RUBY
    "app/views/orders/loaded.html.erb" => "def Parcel.new = 17\n",
    "app/views/orders/percent.html.erb" => "  % define_singleton_method(:amount) { 17 }\n",
    "spec/rails_helper.rb" => "require 'rspec/rails'\n",
    "spec/models/probe_spec.rb" => <<~RUBY
      require "rails_helper"

      RSpec.describe Order do
        let(:status) { :paid }
        let(:label) { :paid }
        let(:code) { :paid }
        let(:amount) { :paid }
        it do
          ERB.new(File.read(Rails.root.join("app/views/orders/status.html.erb"))).result(proc {}.binding)
          status
        end
        it do
          ERB.new(File.read(Rails.root.join("app/views/orders/indirect.html.erb"))).result(proc {}.binding)
          label
        end
        it do
          template = ERB.new(File.read(Rails.root.join("app/views/orders/direct.html.erb")))
          template.result(proc {}.binding)
          code
        end
        it do
          ERB.new(File.read(Rails.root.join("app/views/orders/percent.html.erb")).strip, trim_mode: "%").result(proc {}.binding)
          amount
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["an indirect replacement", nil, "17", "Sigfactory::Specs::Group*L3#label"],
  ["a definition beside prose", nil, "17", "Sigfactory::Specs::Group*L3#code"],
  ["an executable tag after an escaped opener", nil, "17", "Sigfactory::Specs::Group*L3#status"],
  ["a percent line after stripping whitespace", nil, "17", "Sigfactory::Specs::Group*L3#amount"]
].freeze
