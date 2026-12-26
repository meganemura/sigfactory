# frozen_string_literal: true

# Run in a separate Ruby process with the lib under review on the load
# path. Exercise lexical lookup and the post-boot source filter together.
# This models the body of page. It does not start a browser.
require "sigfactory"

changed = Sigfactory::Workspace::SPELLED.fetch("Capybara::DSL#page")
sources = [
  "Capybara::DSL::Capybara = Fake",
  "module ExtraShelf; end; module ExtraShelf::Capybara; def self.current_session = 42; end; Capybara::DSL.send(:include, ExtraShelf)",
  "(x, Capybara::DSL::Capybara) = [1, Fake]",
  "for Capybara::DSL::Capybara in [Fake]; end",
  "Capybara::DSL.const_set(%s[Capybara], Fake)",
  "module Extra; Capybara, X = Fake, 1; end; Capybara::DSL.include Extra",
  "module Extra; Capybara, X = Fake, 1; end; Capybara::DSL.prepend Extra"
]
sources.each do |source|
  # Top-level lookup matters. An enclosing test module would give
  # Capybara lexical priority over constants in DSL ancestors.
  program = <<~CODE
    Fake = Struct.new(:current_session).new(42)
    module Capybara
      def self.current_session = :original
      module DSL
        def page = Capybara.current_session
      end
    end
    host = Object.new.extend(Capybara::DSL)
    raise "bad control" unless host.page == :original
    #{source}
    raise "no displacement" unless host.page == 42
  CODE
  raise source unless system(RbConfig.ruby, "-e", program)
  raise "missed displacement: #{source}" unless changed.match?(source)
end
raise "normal inclusion blocked" if changed.match?("include ::Capybara::DSL")

puts "#{sources.size} runtime displacements detected"
