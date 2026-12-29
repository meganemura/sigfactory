# frozen_string_literal: true

require "json"
require "prism"
require "set"

module Chain
  class DefinitionInventory
    DYNAMIC = %i[define_method define_singleton_method prepend extend eval class_eval
      module_eval instance_eval include alias_method remove_method undef_method const_set
      autoload require require_relative load].freeze
    attr_reader :items

    def initialize
      @items = Hash.new { |h,k| h[k] = [] }
    end

    def scan(node,path,deferred = false)
      deferred ||= Prism::DefNode === node || Prism::BlockNode === node || Prism::LambdaNode === node
      case node
      when Prism::DefNode
        items[:singleton] << [path,node.location.start_line] if node.receiver
        items[:missing] << [path,node.location.start_line] if node.name == :method_missing
      when Prism::SingletonClassNode
        items[:singleton] << [path,node.location.start_line]
      when Prism::CallNode
        if DYNAMIC.include?(node.name)
          items[node.name] << [path,node.location.start_line]
          items[:deferred] << [path,node.location.start_line,node.name] if deferred
        end
        if node.name == :env && node.receiver&.slice&.delete_prefix("::") == "Rails"
          items[:environment] << [path,node.location.start_line]
        end
        items[:gem_group] << [path,node.location.start_line] if path == "Gemfile" && node.name == :group
      end
      node.compact_child_nodes.each { |child| scan(child,path,deferred) }
    end

    def read(path,label)
      tree = Prism.parse_file(path)
      items[:unreadable] << label unless tree.success?
      scan(tree.value,label)
    rescue SystemCallError,ArgumentError,SystemStackError
      items[:unreadable] << label
    end

    def inventory(dir,gems)
      roots,features,hooks,env = JSON.parse(File.read(File.join(dir,"out/load.json")))
      raise "Unexpected environment" unless env == "test"
      loaded = features.to_set
      table = JSON.parse(File.read(File.join(dir,"out/table.json")))
      items[:pending_hooks] = hooks
      items[:later] = table.fetch("later")
      app = File.join(dir,"app")
      Dir.glob("{app,config,extras,lib}/**/*.{rb,rake}",base:app).push("Gemfile","Rakefile").each do |path|
        if !loaded.include?("/runbox/app/#{path}")
          if path.start_with?("lib/","extras/") || path.end_with?(".rake") || path == "Rakefile"
            items[:late_app] << path
          elsif roots.any? { |r| path.start_with?("#{r}/") }
            items[:not_loaded] << path
          end
        end
        items[:environment_file] << path if path.start_with?("config/environments/")
        read(File.join(app,path),path)
      end
      dirs = features.filter_map { |f| f[%r{\A/runbox/gems/.*?/lib/}] }.uniq
      installed = Dir.glob("ruby/*/{gems/*/lib,bundler/gems/*/lib,bundler/gems/*/*/lib}",base:gems)
      dirs |= installed.map { |path| "/runbox/gems/#{path}/" }
      dirs.each do |prefix|
        local = File.join(gems,prefix.delete_prefix("/runbox/gems/"))
        unless File.directory?(local)
          items[:unreadable] << prefix
          next
        end
        Dir.glob("**/*.{rb,rake}",base:local).each do |file|
          path = prefix+file
          items[:late_gem] << path unless loaded.include?(path)
          read(File.join(local,file),path)
        end
      end
      { modules: table.fetch("modules").size, hooks: hooks.sum(&:last),
        candidates: items.transform_values(&:size) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |dir,gems|
    scan = Chain::DefinitionInventory.new
    p scan.inventory(dir,gems)
    File.write(File.join(dir,"out/candidates.json"),JSON.generate(scan.items))
  end
end
