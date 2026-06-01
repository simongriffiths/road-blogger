# ROAD Framework Reference Specs

The files in this directory are inherited ROAD framework reference specifications.

They are not the current ROAD Blogger product requirements. ROAD Blogger's active product and design documents live in `docs/`.

Use these specs only as implementation guidance for shared mechanics such as:

- SQLcl runner behaviour
- ORDS API style
- authentication and security patterns
- automated testing conventions
- React/admin app conventions
- database-backed UI asset delivery, where still relevant for an admin UI

Some framework specs describe the older standard ROAD model where public UI assets are served from ADB ORDS in a same-origin deployment. That is no longer the ROAD Blogger product model.

Current ROAD Blogger decisions:

- public website files are hosted outside ADB
- ROAD Blogger provides add-on services through ADB + ORDS
- Hugo Markdown indexing uses SQLcl-backed deployment tooling
- public product requirements are defined in `docs/prd.md`
- concrete endpoint definitions are defined in `docs/api-contract.md`
