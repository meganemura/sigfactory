# frozen_string_literal: true

# A file that a library reads as text runs on an object of the library's.
# The gems here are small ones of the test's own that read the files as
# importmap-rails, Puma, and SitemapGenerator do.
require "test_helper"

class LibraryFilesTest < Minitest::Test
  Files = Sigfactory::LibraryFiles

  GEMS = {
    "importmap-rails" => { "importmap-rails.rb" => <<~RUBY },
      module Importmap
        class Map
          def draw(path = nil) = tap { instance_eval(File.read(path), path.to_s) }
          def pin(name, to: nil, preload: true) = name
        end

        class Engine < ::Rails::Engine
          Rails::Application.send(:attr_accessor, :importmap)
          config.importmap = ActiveSupport::OrderedOptions.new
          config.importmap.paths = []
          initializer "importmap" do |app|
            app.importmap = Importmap::Map.new
            app.config.importmap.paths << app.root.join("config/importmap.rb")
            app.config.importmap.paths.each { |path| app.importmap.draw(path) if File.exist?(path) }
          end
        end
      end
    RUBY
    "puma" => { "puma.rb" => "module Puma\nend\n", "puma/configuration.rb" => <<~RUBY },
      module Puma
        class DSL
          def threads(min, max = min) = [min, max]
          def before_fork(&block) = block
          def _load_from(path) = instance_eval(File.read(path), path, 1)
        end

        class Configuration
          def initialize(options = {}) = @options = options

          def load
            file = ["config/puma/\#{@options[:environment]}.rb", "config/puma.rb"].find { File.exist?(_1) }
            DSL.new._load_from(file) if file
          end
        end
      end
    RUBY
    "sitemap_generator" => { "sitemap_generator.rb" => <<~RUBY }
      module SitemapGenerator
        class Application
          def root = Rails.root
        end

        class Interpreter
          include Rails.application.routes.url_helpers

          def add(*args) = args
          def self.run = new.instance_eval(File.read(SitemapGenerator.app.root + "config/sitemap.rb"))
        end

        def self.app = @app ||= Application.new
        def self.create = yield
      end
    RUBY
  }.freeze

  # A copy of the shop whose boot activates the named gems, with config/
  # checked and the files given.
  def shop(gems, files)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      gems.each do |name|
        lib = File.join(dir, "gems/#{name}/lib")
        GEMS.fetch(name).each { |path, text| Probe.write(lib, path, text) }
        Probe.write(dir, "gems/#{name}/#{name}.gemspec", "Gem::Specification.new { |s| s.name = #{name.dump}; s.version = '1'; s.summary = 'a test'; s.authors = ['a test']; s.files = []; s.instance_variable_set(:@full_gem_path, __dir__) }\n")
      end
      activate = gems.map { |name| "Gem::Specification.load(File.expand_path(\"../gems/#{name}/#{name}.gemspec\", __dir__)).activate unless Gem.loaded_specs.key?(#{name.dump})\n" }
      required = gems.include?("importmap-rails") ? "require \"importmap-rails\"\n" : ""
      path = File.join(dir, "config/application.rb")
      text = File.read(path)
      changed = text.sub(/^module /) { "#{activate.join}#{required}module " }
      refute_equal text, changed
      File.write(path, changed)
      File.write(File.join(dir, "config/sigfactory.rb"), "\nSigfactory.check_scripts = true\n", mode: "a")
      files.each { |name, source| Probe.write(dir, name, source) }
      yield dir
    end
  end

  def lines(out) = out.lines.grep(%r{\Aconfig/(importmap|puma|sitemap)}).map(&:chomp)

  def test_each_file_runs_on_the_object_its_library_gives
    files = {
      "config/importmap.rb" => "pin \"application\"\npinn \"cart\" if ENV[\"CART\"]\n",
      "config/puma.rb" => <<~RUBY,
        count = Integer(ENV.fetch("COUNT", "3"))
        threads count, count
        def lanes = 2
        threads lanes
        thread count
        before_fork { puts "forked" }
        class Lane
          def open = threads(1)
        end
        File.write("ran.txt", "the app's own line ran")
      RUBY
      "config/puma/production.rb" => "threads 5\nworker 5\n",
      "config/sitemap.rb" => <<~RUBY
        SitemapGenerator.create do
          add "/about"
          Order.find_each { |order| add order_path(order), lastmod: order.updated_at }
          ad "/about"
          order_pth(1)
        end
      RUBY
    }
    shop(GEMS.keys, files) do |dir|
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal [
        "config/importmap.rb:2:0: [error] Type `::Importmap::Map` does not have method `pinn`",
        "config/puma.rb:5:0: [error] Type `::Puma::DSL` does not have method `thread`",
        "config/puma.rb:8:13: [error] Type `::Lane` does not have method `threads`",
        "config/puma/production.rb:2:0: [error] Type `::Puma::DSL` does not have method `worker`",
        "config/sitemap.rb:4:2: [error] Type `::SitemapGenerator::Interpreter` does not have method `ad`",
        "config/sitemap.rb:5:2: [error] Type `::SitemapGenerator::Interpreter` does not have method `order_pth`"
      ], lines(out), [out, err].join("\n---\n")
      refute File.exist?(File.join(dir, "ran.txt"))
      _, frozen, = Shop.sigfactory(dir, "check", "--no-baseline", "--frozen")
      assert_equal lines(out), lines(frozen)
    end
  end

  def test_a_file_no_one_object_runs_keeps_its_findings
    files = {
      # The boot gave the map a method of its own, which no class answers.
      "config/importmap.rb" => "pin \"application\"\n",
      "config/initializers/map.rb" => "Rails.application.config.after_initialize { |app| app.importmap.define_singleton_method(:pinn) { |name| pin(name) } }\n",
      # The app's bundle holds no Puma.
      "config/puma.rb" => "threads 3\n"
    }
    shop(["importmap-rails"], files) do |dir|
      _, out, err = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal [
        "config/importmap.rb:1:0: [error] Type `::Object` does not have method `pin`",
        "config/puma.rb:1:0: [error] Type `::Object` does not have method `threads`"
      ], lines(out), [out, err].join("\n---\n")
      _, untyped, = Shop.sigfactory(dir, "untyped", "--all")
      assert_equal [
        "config/importmap.rb top level: it runs on an object with methods of its own, so the checker reads it as Object",
        "config/puma.rb top level: no library of the app reads it, so the checker reads it as Object"
      ], lines(untyped)
    end
  end

  def test_only_each_librarys_default_place_is_asked_about
    paths = %w[config/puma.rb config/puma/production.rb config/puma/a/b.rb config/importmap.rb config/importmaps/admin.rb config/sitemap.rb lib/config/puma.rb config/pumas.rb config/puma.rb.bak]
    assert_equal %w[config/importmap.rb config/puma.rb config/puma/production.rb config/sitemap.rb], Files.among(paths)
  end

  def test_the_note_moves_no_line
    text, why = Files.wrap("threads 3", "Puma::DSL")
    assert_equal ["threads 3\n# @type self: ::Puma::DSL\n", nil], [text, why]
    assert_equal [nil, "it does not parse"], Files.wrap("threads (", "Puma::DSL")
  end
end
