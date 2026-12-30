# CLAUDE.md

This is a multi-customer Salesforce DX repo. Each customer org has its own package directory, `customers/{env}-{alias}/`, which is mapped to its org in `customers/customers.json`. `force-app/` is intentionally empty. See README.md for the Org Guard workflow.

Knowledge about the 360 products we install (InstantDocs, Call Anchor, SMS App, 360 CTI, …) lives in `products/<product>/`. See `products/README.md`.

The rules live in `critical-instructions/`. Edit them there, not here. Follow them every time you create or change metadata, or run a deploy or data operation.

## Instruction hierarchy

1. **Global (always applies):** the files imported below.
2. **Product (when the task touches a product):** `products/<product>/README.md`, section "Rules in this repo". Product rules add to the global rules; the README already lists where the product's KB text differs from the global rules and what to do instead.
3. **Customer (optional):** `customers/<customer>/CLAUDE.md`. Before working in a customer folder, check whether that file exists and read it. Customer rules add to the global rules. **If a customer or product rule conflicts with a global rule, stop and ask the user which one to follow. Don't pick either one yourself.** Name both rules and what each would mean for the task. The answer covers only the current task, unless the user says to make it permanent. New customer files start from `critical-instructions/templates/customer-CLAUDE.md`.
4. If a task would break a rule at any level, stop and ask. Do not work around it.

## Global rules

@critical-instructions/00-safety-and-deploy.md
@critical-instructions/apex.md
@critical-instructions/objects-and-fields.md
@critical-instructions/lwc.md
@critical-instructions/flows.md
@critical-instructions/data-operations.md
@critical-instructions/products.md
