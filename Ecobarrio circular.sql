DROP DATABASE IF EXISTS ecobarrio_circular;
CREATE DATABASE ecobarrio_circular CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE ecobarrio_circular;

CREATE TABLE comuna (
    id_comuna INT AUTO_INCREMENT PRIMARY KEY,
    nombre_comuna VARCHAR(80) NOT NULL UNIQUE,
    sector_rm VARCHAR(50) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE centro_acopio (
    id_centro INT AUTO_INCREMENT PRIMARY KEY,
    nombre_centro VARCHAR(120) NOT NULL,
    tipo_nivel ENUM('Sede Central', 'Centro Zonal', 'Punto Limpio Barrial') NOT NULL,
    direccion VARCHAR(150) NOT NULL,
    id_comuna INT NOT NULL,
    id_centro_padre INT NULL,
    capacidad_max_kg DECIMAL(10,2) NOT NULL,
    estado ENUM('Activo', 'Inactivo', 'Emergencia') DEFAULT 'Activo',
    CONSTRAINT fk_centro_comuna FOREIGN KEY (id_comuna) REFERENCES comuna(id_comuna),
    CONSTRAINT fk_centro_padre FOREIGN KEY (id_centro_padre) REFERENCES centro_acopio(id_centro)
) ENGINE=InnoDB;

CREATE TABLE socio (
    id_socio INT AUTO_INCREMENT PRIMARY KEY,
    rut_socio VARCHAR(12) NOT NULL UNIQUE,
    nombre_razon_social VARCHAR(120) NOT NULL,
    tipo_socio ENUM('Vecino', 'Junta de Vecinos', 'Comercio Local') NOT NULL,
    telefono VARCHAR(20) NOT NULL,
    correo VARCHAR(100) UNIQUE,
    direccion VARCHAR(150) NOT NULL,
    id_comuna INT NOT NULL,
    saldo_puntos_verdes INT NOT NULL DEFAULT 0,
    fecha_registro DATE NOT NULL,
    CONSTRAINT fk_socio_comuna FOREIGN KEY (id_comuna) REFERENCES comuna(id_comuna)
) ENGINE=InnoDB;

CREATE TABLE monitor (
    id_monitor INT AUTO_INCREMENT PRIMARY KEY,
    rut_monitor VARCHAR(12) NOT NULL UNIQUE,
    nombre_completo VARCHAR(120) NOT NULL,
    telefono VARCHAR(20) NOT NULL,
    id_centro_asignado INT NOT NULL,
    activo BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT fk_monitor_centro FOREIGN KEY (id_centro_asignado) REFERENCES centro_acopio(id_centro)
) ENGINE=InnoDB;

CREATE TABLE material (
    id_material INT AUTO_INCREMENT PRIMARY KEY,
    codigo_material VARCHAR(20) NOT NULL UNIQUE,
    nombre_material VARCHAR(100) NOT NULL,
    categoria ENUM('Plásticos', 'Vidrios', 'Metales', 'Cartones y Papeles', 'Electrónicos Menores') NOT NULL,
    puntos_por_kg INT NOT NULL,
    precio_venta_kg_clp DECIMAL(10,2) NOT NULL,
    especificaciones_tecnicas JSON NOT NULL
) ENGINE=InnoDB;

CREATE TABLE entrega (
    id_entrega INT AUTO_INCREMENT PRIMARY KEY,
    fecha_hora DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    id_socio INT NOT NULL,
    id_centro_recepcion INT NOT NULL,
    id_monitor INT NOT NULL,
    observaciones VARCHAR(255),
    CONSTRAINT fk_entrega_socio FOREIGN KEY (id_socio) REFERENCES socio(id_socio),
    CONSTRAINT fk_entrega_centro FOREIGN KEY (id_centro_recepcion) REFERENCES centro_acopio(id_centro),
    CONSTRAINT fk_entrega_monitor FOREIGN KEY (id_monitor) REFERENCES monitor(id_monitor)
) ENGINE=InnoDB;

CREATE TABLE detalle_entrega (
    id_detalle_entrega INT AUTO_INCREMENT PRIMARY KEY,
    id_entrega INT NOT NULL,
    id_material INT NOT NULL,
    peso_kg DECIMAL(8,2) NOT NULL CHECK (peso_kg > 0),
    puntos_generados INT NOT NULL DEFAULT 0,
    CONSTRAINT fk_det_entrega FOREIGN KEY (id_entrega) REFERENCES entrega(id_entrega),
    CONSTRAINT fk_det_material FOREIGN KEY (id_material) REFERENCES material(id_material)
) ENGINE=InnoDB;

CREATE TABLE auditoria_alerta (
    id_alerta INT AUTO_INCREMENT PRIMARY KEY,
    id_entrega INT NOT NULL,
    id_socio INT NOT NULL,
    id_material INT NOT NULL,
    peso_detectado_kg DECIMAL(8,2) NOT NULL,
    mensaje_alerta VARCHAR(255) NOT NULL,
    fecha_alerta DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    estado_revision ENUM('Pendiente', 'Validado Comercial', 'Rechazado') DEFAULT 'Pendiente',
    CONSTRAINT fk_alerta_entrega FOREIGN KEY (id_entrega) REFERENCES entrega(id_entrega),
    CONSTRAINT fk_alerta_socio FOREIGN KEY (id_socio) REFERENCES socio(id_socio),
    CONSTRAINT fk_alerta_material FOREIGN KEY (id_material) REFERENCES material(id_material)
) ENGINE=InnoDB;

CREATE TABLE planta_recicladora (
    id_planta INT AUTO_INCREMENT PRIMARY KEY,
    rut_empresa VARCHAR(12) NOT NULL UNIQUE,
    razon_social VARCHAR(120) NOT NULL,
    contacto_comercial VARCHAR(100) NOT NULL,
    telefono VARCHAR(20) NOT NULL,
    direccion VARCHAR(150) NOT NULL,
    id_comuna INT NOT NULL,
    CONSTRAINT fk_planta_comuna FOREIGN KEY (id_comuna) REFERENCES comuna(id_comuna)
) ENGINE=InnoDB;

CREATE TABLE orden_despacho (
    id_despacho INT AUTO_INCREMENT PRIMARY KEY,
    fecha_retiro DATE NOT NULL,
    id_planta INT NOT NULL,
    id_sede_origen INT NOT NULL,
    monto_total_clp DECIMAL(12,2) NOT NULL DEFAULT 0,
    estado_despacho ENUM('Programado', 'Retirado', 'Pagado') DEFAULT 'Programado',
    CONSTRAINT fk_despacho_planta FOREIGN KEY (id_planta) REFERENCES planta_recicladora(id_planta),
    CONSTRAINT fk_despacho_sede FOREIGN KEY (id_sede_origen) REFERENCES centro_acopio(id_centro)
) ENGINE=InnoDB;

CREATE TABLE detalle_despacho (
    id_detalle_despacho INT AUTO_INCREMENT PRIMARY KEY,
    id_despacho INT NOT NULL,
    id_material INT NOT NULL,
    peso_vendido_kg DECIMAL(10,2) NOT NULL CHECK (peso_vendido_kg > 0),
    precio_acordado_kg_clp DECIMAL(10,2) NOT NULL,
    subtotal_clp DECIMAL(12,2) NOT NULL,
    CONSTRAINT fk_detdesp_orden FOREIGN KEY (id_despacho) REFERENCES orden_despacho(id_despacho),
    CONSTRAINT fk_detdesp_material FOREIGN KEY (id_material) REFERENCES material(id_material)
) ENGINE=InnoDB;

DELIMITER //

CREATE TRIGGER trg_calcular_puntos_detalle
BEFORE INSERT ON detalle_entrega
FOR EACH ROW
BEGIN
    DECLARE v_puntos_kg INT;
    SELECT puntos_por_kg INTO v_puntos_kg
    FROM material
    WHERE id_material = NEW.id_material;
    
    SET NEW.puntos_generados = ROUND(NEW.peso_kg * v_puntos_kg);
END //

CREATE TRIGGER trg_actualizar_saldo_y_auditar
AFTER INSERT ON detalle_entrega
FOR EACH ROW
BEGIN
    DECLARE v_id_socio INT;
    
    SELECT id_socio INTO v_id_socio
    FROM entrega
    WHERE id_entrega = NEW.id_entrega;
    
    UPDATE socio
    SET saldo_puntos_verdes = saldo_puntos_verdes + NEW.puntos_generados
    WHERE id_socio = v_id_socio;
    
    IF NEW.peso_kg > 50.00 THEN
        INSERT INTO auditoria_alerta (id_entrega, id_socio, id_material, peso_detectado_kg, mensaje_alerta)
        VALUES (
            NEW.id_entrega,
            v_id_socio,
            NEW.id_material,
            NEW.peso_kg,
            CONCAT('ALERTA: Entrega individual de ', NEW.peso_kg, ' kg supera el umbral de 50 kg (Posible acopio comercial no declarado).')
        );
    END IF;
END //

DELIMITER ;


INSERT INTO comuna (nombre_comuna, sector_rm) VALUES
('Macul', 'Suroriente'),
('Ñuñoa', 'Oriente'),
('La Florida', 'Suroriente'),
('Quilicura', 'Norte');

INSERT INTO centro_acopio (id_centro, nombre_centro, tipo_nivel, direccion, id_comuna, id_centro_padre, capacidad_max_kg) VALUES
(1, 'Planta Central EcoBarrio RM', 'Sede Central', 'Av. Quilín 4520', 1, NULL, 50000.00),
(2, 'Centro Zonal Suroriente', 'Centro Zonal', 'Av. Macul 2890', 1, 1, 12000.00),
(3, 'Centro Zonal Oriente', 'Centro Zonal', 'Av. Irarrázaval 3410', 2, 1, 10000.00),
(4, 'Punto Limpio Plaza Ñuñoa', 'Punto Limpio Barrial', 'Jorge Washington 110', 2, 3, 1500.00),
(5, 'Punto Limpio Villa Macul', 'Punto Limpio Barrial', 'Av. Pedro de Valdivia 5820', 1, 2, 1800.00),
(6, 'Punto Limpio Junta Vecinos Los Olivos', 'Punto Limpio Barrial', 'Walker Martínez 1450', 3, 2, 1200.00);

INSERT INTO socio (rut_socio, nombre_razon_social, tipo_socio, telefono, correo, direccion, id_comuna, fecha_registro) VALUES
('18.452.310-4', 'Camila Morales Soto', 'Vecino', '+56987654321', 'camila.morales@email.cl', 'Los Plátanos 2341', 1, '2026-03-10'),
('76.890.123-K', 'Minimarket El Sol Ltda.', 'Comercio Local', '+56976543210', 'contacto@minimarketelsol.cl', 'Av. Macul 3120', 1, '2026-04-02'),
('65.432.198-7', 'JJ.VV. Parque Botánico', 'Junta de Vecinos', '+56965432109', 'directiva@jjvvbotanico.cl', 'Exequiel Fernández 1980', 2, '2026-05-15'),
('15.987.654-2', 'Rodrigo Valenzuela Pérez', 'Vecino', '+56954321098', 'r.valenzuela@email.cl', 'Sucre 1120', 2, '2026-06-20');

INSERT INTO monitor (rut_monitor, nombre_completo, telefono, id_centro_asignado) VALUES
('19.234.567-8', 'Javiera Contreras Rojas', '+56911223344', 5),
('20.345.678-9', 'Matías Espinoza Muñoz', '+56922334455', 4);

INSERT INTO material (codigo_material, nombre_material, categoria, puntos_por_kg, precio_venta_kg_clp, especificaciones_tecnicas) VALUES
('MAT-PET1', 'Botellas PET Transparente', 'Plásticos', 15, 320.00,
 '{"polimero": "PET-1", "limpieza_requerida": "Enjuagado sin restos orgánicos", "retiro_etiquetas": true, "aplastado": true}'),
('MAT-PEAD', 'Envases PEAD Alta Densidad', 'Plásticos', 12, 280.00,
 '{"polimero": "PEAD-2", "limpieza_requerida": "Sin residuos químicos", "retiro_etiquetas": false, "colores_aceptados": ["blanco", "azul", "natural"]}'),
('MAT-CART', 'Cartón Corrugado Limpio', 'Cartones y Papeles', 8, 140.00,
 '{"humedad_max_pct": 10, "libre_de_grasa": true, "retiro_cinta_adhesiva": true, "formato": "Plegado"}'),
('MAT-VIDR', 'Vidrio Transparente y Ámbar', 'Vidrios', 6, 95.00,
 '{"separacion_color": true, "retiro_tapas_metalicas": true, "acepta_vidrio_plano": false}'),
('MAT-RAEE', 'Residuos Electrónicos Menores', 'Electrónicos Menores', 40, 1250.00,
 '{"estado_bateria": "Sin hinchazón ni fuga", "componentes_peligrosos": ["litio", "plomo"], "voltaje_max_v": 24, "requiere_aislamiento": true}');

INSERT INTO entrega (fecha_hora, id_socio, id_centro_recepcion, id_monitor, observaciones) VALUES
('2026-11-10 10:30:00', 1, 5, 1, 'Entrega domiciliaria semanal limpia'),
('2026-11-12 16:15:00', 2, 5, 1, 'Acopio acumulado de cajas de embalaje comercial'),
('2026-11-15 11:00:00', 3, 4, 2, 'Operativo reciclaje comunitario sábado'),
('2026-11-18 17:40:00', 4, 4, 2, 'Entrega de cables y cargadores en desuso');

INSERT INTO detalle_entrega (id_entrega, id_material, peso_kg) VALUES
(1, 1, 8.50),
(1, 4, 12.00),
(2, 3, 68.00),
(3, 1, 22.00),
(3, 2, 15.50),
(4, 5, 4.20);

INSERT INTO planta_recicladora (rut_empresa, razon_social, contacto_comercial, telefono, direccion, id_comuna) VALUES
('96.777.888-1', 'Reciclajes Industriales del Norte S.A.', 'Ing. Fernando Lagos', '+56224455667', 'Av. Américo Vespucio 1890', 4),
('77.111.222-3', 'EcoPapel y Cartones Chile Ltda.', 'Sofía Bustamante', '+56228899001', 'Camino Lonquén 7420', 3);

INSERT INTO orden_despacho (fecha_retiro, id_planta, id_sede_origen, monto_total_clp, estado_despacho) VALUES
('2026-11-25', 1, 1, 21450.00, 'Pagado'),
('2026-11-28', 2, 1, 14000.00, 'Retirado');

INSERT INTO detalle_despacho (id_despacho, id_material, peso_vendido_kg, precio_acordado_kg_clp, subtotal_clp) VALUES
(1, 1, 50.00, 320.00, 16000.00),
(1, 5, 4.36, 1250.00, 5450.00),
(2, 3, 100.00, 140.00, 14000.00);

CREATE USER IF NOT EXISTS 'administrador_cooperativa'@'localhost' IDENTIFIED BY 'EcoAdmin2026!';
CREATE USER IF NOT EXISTS 'monitor_terreno'@'localhost' IDENTIFIED BY 'EcoMonitor2026!';

GRANT ALL PRIVILEGES ON ecobarrio_circular.* TO 'administrador_cooperativa'@'localhost';

GRANT SELECT ON ecobarrio_circular.material TO 'monitor_terreno'@'localhost';
GRANT SELECT ON ecobarrio_circular.centro_acopio TO 'monitor_terreno'@'localhost';
GRANT SELECT ON ecobarrio_circular.socio TO 'monitor_terreno'@'localhost';
GRANT SELECT, INSERT ON ecobarrio_circular.entrega TO 'monitor_terreno'@'localhost';
GRANT SELECT, INSERT ON ecobarrio_circular.detalle_entrega TO 'monitor_terreno'@'localhost';

FLUSH PRIVILEGES;

WITH RECURSIVE jerarquia_centros AS (
    SELECT 
        id_centro,
        nombre_centro,
        tipo_nivel,
        id_centro_padre,
        1 AS nivel_profundidad,
        CAST(nombre_centro AS CHAR(500)) AS ruta_jerarquica
    FROM centro_acopio
    WHERE id_centro_padre IS NULL
    
    UNION ALL
    
    SELECT 
        c.id_centro,
        c.nombre_centro,
        c.tipo_nivel,
        c.id_centro_padre,
        jc.nivel_profundidad + 1,
        CONCAT(jc.ruta_jerarquica, ' -> ', c.nombre_centro)
    FROM centro_acopio c
    INNER JOIN jerarquia_centros jc ON c.id_centro_padre = jc.id_centro
)
SELECT 
    id_centro,
    tipo_nivel,
    nombre_centro,
    nivel_profundidad,
    ruta_jerarquica
FROM jerarquia_centros
ORDER BY nivel_profundidad, id_centro;

SELECT 
    codigo_material,
    nombre_material,
    categoria,
    JSON_UNQUOTE(JSON_EXTRACT(especificaciones_tecnicas, '$.polimero')) AS tipo_polimero,
    JSON_UNQUOTE(JSON_EXTRACT(especificaciones_tecnicas, '$.limpieza_requerida')) AS requisito_limpieza,
    JSON_EXTRACT(especificaciones_tecnicas, '$.componentes_peligrosos') AS componentes_peligrosos
FROM material
WHERE categoria IN ('Plásticos', 'Electrónicos Menores');

SELECT 
    s.rut_socio,
    s.nombre_razon_social,
    s.tipo_socio,
    c.nombre_comuna,
    COUNT(DISTINCT e.id_entrega) AS total_entregas,
    SUM(de.peso_kg) AS total_kg_reciclados,
    SUM(de.puntos_generados) AS puntos_calculados_historial,
    s.saldo_puntos_verdes AS saldo_actual_trigger
FROM socio s
INNER JOIN comuna c ON s.id_comuna = c.id_comuna
LEFT JOIN entrega e ON s.id_socio = e.id_socio
LEFT JOIN detalle_entrega de ON e.id_entrega = de.id_entrega
GROUP BY s.id_socio, s.rut_socio, s.nombre_razon_social, s.tipo_socio, c.nombre_comuna, s.saldo_puntos_verdes
ORDER BY total_kg_reciclados DESC;

SELECT 
    a.id_alerta,
    a.fecha_alerta,
    s.nombre_razon_social AS socio,
    s.tipo_socio,
    m.nombre_material,
    a.peso_detectado_kg,
    a.mensaje_alerta,
    a.estado_revision
FROM auditoria_alerta a
INNER JOIN socio s ON a.id_socio = s.id_socio
INNER JOIN material m ON a.id_material = m.id_material;

SELECT 
    m.categoria,
    m.nombre_material,
    SUM(dd.peso_vendido_kg) AS total_kg_vendidos,
    SUM(dd.subtotal_clp) AS ingresos_totales_clp
FROM detalle_despacho dd
INNER JOIN material m ON dd.id_material = m.id_material
INNER JOIN orden_despacho od ON dd.id_despacho = od.id_despacho
GROUP BY m.categoria, m.nombre_material
ORDER BY ingresos_totales_clp DESC;