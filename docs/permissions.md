# Permissions

Roles and their permissions are data (`company_roles`, `company_role_permissions`, `staff_roles`, `staff_role_permissions`), so staff can change them with the role procedures in [admin.md](admin.md). Reads that need a permission are in [reads.md](reads.md); any staff member can list roles, permissions, settings and planned changes. A role also has every permission of the role it inherits from. The tables below list the permissions and which roles hold them.

## Company permissions

| Permission | Code | Employee | Manager | Owner |
| --- | --- | --- | --- | --- |
| Request access or a reservation | none, any current member | Yes | Yes | Yes |
| Invite and remove members | member.invite, member.remove | No | Yes | Yes |
| Manage user groups | group.manage | No | Yes | Yes |
| Accept or reject requests | request.decide | No | Yes | Yes |
| Give access grants on company reservations | access.grant | No | Yes | Yes |
| Book for the company and buy its tokens | reservation.book_direct | No | Yes | Yes |
| See the company balance, allowance and unpaid payments | balance.view | No | Yes | Yes |
| Start, change and end the subscription and its payment method | subscription.manage | No | No | Yes |
| Give or take away the manager role | manager.assign | No | No | Yes |
| Transfer ownership | ownership.transfer | No | No | Yes |
| Change the company details | company.manage | No | No | Yes |

Every company always has at least one current owner. The owner and employee roles keep their names because the code finds them by name.

## Staff permissions

A building-level code works only in the building of the role assignment; its `_any` pair works in every building. "All buildings" below means the `_any` code.

| Permission | Code | Cleaner or stocker | Security | Building manager | Space admin | Building admin | Finance admin | System admin |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Enter spaces without a reservation | space.enter | Assigned buildings | Assigned buildings | Assigned buildings | No | No | No | All buildings |
| Add and change rooms and spaces | space.manage | No | No | Assigned buildings | All buildings | All buildings | No | All buildings |
| Set floor, room and space layout | layout.manage | No | No | Assigned buildings | All buildings | All buildings | No | All buildings |
| Change token costs of spaces | space.price | No | No | Assigned buildings | All buildings | All buildings | No | All buildings |
| Mark spaces out of order | space.out_of_order | No | No | Assigned buildings | All buildings | All buildings | No | All buildings |
| Cancel a client's single reservation and list a building's reservations | reservation.cancel | No | No | Assigned buildings | No | All buildings | No | All buildings |
| Add and change space types | space_type.manage | No | No | No | Yes | Yes | No | Yes |
| Add buildings; change buildings, floors, opening hours and closed days; read the entry log | building.create, building.manage | No | No | No | No | All buildings | No | All buildings |
| Change token prices and tier prices | price.manage | No | No | No | No | No | Yes | Yes |
| Add, change and retire tiers and their allowances | tier.manage | No | No | No | No | No | Yes | Yes |
| Add and retire currencies | currency.manage | No | No | No | No | No | Yes | Yes |
| Issue invoices, look up clients and list their payments | invoice.issue | No | No | No | No | No | Yes | Yes |
| Pay staff and list their payments | staff.pay | No | No | No | No | No | Yes | Yes |
| Add, change and list staff, assign staff roles | staff.manage | No | No | No | No | No | No | Yes |
| Add and change staff roles and their permissions | staff_role.manage | No | No | No | No | No | No | Yes |
| Add and change company roles and their permissions | company_role.manage | No | No | No | No | No | No | Yes |
| Look up, block and unblock clients | client.block | No | No | No | No | No | No | Yes |
| See a company's members and give one the owner role when every owner is blocked | company_owner.reassign | No | No | No | No | No | No | Yes |
| Change settings | settings.manage | No | No | No | No | No | No | Yes |
| See the change history | history.view | No | No | No | No | No | No | Yes |

The system admin role always holds every staff permission: a new permission is given to it automatically and none can be taken from it. There is always at least one system admin, and the role keeps its name.
