# PR #400 enables the helper-render allowlist by default.
# ViewVariables#helper_param_kept? checks only local variable writes, not
# in-place mutation of `*args` (`args[0] = "other_pages/show"`). When
# `caller_pages/index.html.erb` calls `forward_render("caller_pages/part")`,
# the helper mutates `args[0]` to render `other_pages/show.html.erb` without
# `@label` set, so `@label` is nil at run time while typed ::Integer.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/helpers/forward_render_helper.rb" => <<~RUBY,
      module ForwardRenderHelper
        def forward_render(*args)
          args[0] = "other_pages/show"
          render(*args)
        end
      end
    RUBY
    "app/controllers/other_pages_controller.rb" => <<~RUBY,
      class OtherPagesController < ActionController::Base
        def show
          @label = 1
        end
      end
    RUBY
    "app/controllers/caller_pages_controller.rb" => <<~RUBY,
      class CallerPagesController < ActionController::Base
        def index
        end
      end
    RUBY
    "app/views/other_pages/show.html.erb" => "<%= @label %>\n",
    "app/views/caller_pages/index.html.erb" => "<%= forward_render(\"caller_pages/part\") %>\n",
    "app/views/caller_pages/_part.html.erb" => "ok\n"
  },
  "config" => ["Sigfactory.check_templates = true"]
}.freeze
CASES = [
  ["HR1 mutated *args in helper render", nil, "nil", "Sigfactory::Views::OtherPagesController@label"]
].freeze
