ALTER TABLE staff_building_assignments (
    FOREIGN KEY (id_building) REFERENCES buildings(id_building)
)