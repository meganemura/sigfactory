# Stopped experiments and local replay tools
WIP evidence only. Do not merge or apply to main. These detached worktree diffs include local fixture drift and an intentionally invalid upper bound that suppresses evidence. Never use that bound to generate signatures. The timing script uses the pre-cutover loader and expects both representations. The comparison script takes two generated RBS directories. The scan takes app roots.
- generate-request-bound.patch on c8958320da9045b94d548a778c7f62be613e1af5
- ref-combined-cache.patch on 05b74b033d0b9f119963d951a6787abe5eebe803
- ref-combined-env.patch on 5ca15a3ee31966dde2bc4fa50a3d2ce104bec5dd
- ref-combined-routes.patch on 8be08b7ba0bcd4005341345a76a20de9ae82e2fb
- regen-group-find.patch on 55b486788525bb1eb13aab3ac0b87b2f8d30c6cb
