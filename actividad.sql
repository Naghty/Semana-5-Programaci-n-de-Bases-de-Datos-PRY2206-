VAR v_anno NUMBER
EXEC :v_anno := EXTRACT(YEAR FROM SYSDATE)-1;

DECLARE
    TYPE t_tipo_varray IS VARRAY(2) OF VARCHAR2(50);
    v_tipos t_tipo_varray := t_tipo_varray('Avance en Efectivo','Súper Avance en Efectivo');

    TYPE t_registro IS RECORD (
        run_cliente        CLIENTE.RUN%TYPE,
        nro_tarjeta        TARJETA.NRO_TARJETA%TYPE,
        fecha_transaccion  TRANSACCION.FECHA_TRANSACCION%TYPE,
        tipo_transaccion   TRANSACCION.TIPO_TRANSACCION%TYPE,
        monto_total        NUMBER,
        aporte_sbif        NUMBER
    );
    v_reg t_registro;

    CURSOR c_detalle IS
        SELECT c.run, t.nro_tarjeta, tr.fecha_transaccion, tr.tipo_transaccion,
               tr.monto * (1 + tr.tasa_interes/100) monto_total
        FROM cliente c
        JOIN tarjeta t ON c.id_cliente = t.id_cliente
        JOIN transaccion tr ON t.id_tarjeta = tr.id_tarjeta
        WHERE EXTRACT(YEAR FROM tr.fecha_transaccion) = :v_anno;

    CURSOR c_resumen(p_mes NUMBER, p_anno NUMBER, p_tipo VARCHAR2) IS
        SELECT SUM(tr.monto * (1 + tr.tasa_interes/100))
        FROM tarjeta t
        JOIN transaccion tr ON t.id_tarjeta = tr.id_tarjeta
        WHERE EXTRACT(MONTH FROM tr.fecha_transaccion) = p_mes
          AND EXTRACT(YEAR FROM tr.fecha_transaccion) = p_anno
          AND tr.tipo_transaccion = p_tipo;

    v_aporte_pct APORTE_SBIF.PORCENTAJE%TYPE;
    v_total_registros NUMBER := 0;
    v_iteraciones     NUMBER := 0;

    e_error_iteraciones EXCEPTION;

BEGIN
    EXECUTE IMMEDIATE 'TRUNCATE TABLE DETALLE_APORTE_SBIF';
    EXECUTE IMMEDIATE 'TRUNCATE TABLE RESUMEN_APORTE_SBIF';

    FOR r IN c_detalle LOOP
        v_total_registros := v_total_registros + 1;

        SELECT porcentaje
        INTO v_aporte_pct
        FROM aporte_sbif
        WHERE r.monto_total BETWEEN monto_desde AND monto_hasta;

        v_reg.run_cliente        := r.run;
        v_reg.nro_tarjeta        := r.nro_tarjeta;
        v_reg.fecha_transaccion := r.fecha_transaccion;
        v_reg.tipo_transaccion  := r.tipo_transaccion;
        v_reg.monto_total       := ROUND(r.monto_total);
        v_reg.aporte_sbif       := ROUND(r.monto_total * v_aporte_pct / 100);

        INSERT INTO detalle_aporte_sbif
        VALUES (v_reg.run_cliente, v_reg.nro_tarjeta, v_reg.fecha_transaccion,
                v_reg.tipo_transaccion, v_reg.monto_total, v_reg.aporte_sbif);

        v_iteraciones := v_iteraciones + 1;
    END LOOP;

    IF v_total_registros <> v_iteraciones THEN
        RAISE e_error_iteraciones;
    END IF;

    FOR m IN 1..12 LOOP
        FOR i IN 1..v_tipos.COUNT LOOP
            DECLARE
                v_total_mes  NUMBER;
                v_aporte_mes NUMBER;
            BEGIN
                OPEN c_resumen(m, :v_anno, v_tipos(i));
                FETCH c_resumen INTO v_total_mes;
                CLOSE c_resumen;

                IF v_total_mes IS NOT NULL THEN
                    SELECT porcentaje
                    INTO v_aporte_pct
                    FROM aporte_sbif
                    WHERE v_total_mes BETWEEN monto_desde AND monto_hasta;

                    v_aporte_mes := ROUND(v_total_mes * v_aporte_pct / 100);

                    INSERT INTO resumen_aporte_sbif
                    VALUES (LPAD(m,2,'0')||:v_anno, v_tipos(i),
                            ROUND(v_total_mes), v_aporte_mes);
                END IF;
            END;
        END LOOP;
    END LOOP;

    COMMIT;

EXCEPTION
    WHEN NO_DATA_FOUND THEN
        ROLLBACK;
    WHEN ZERO_DIVIDE THEN
        ROLLBACK;
    WHEN e_error_iteraciones THEN
        ROLLBACK;
    WHEN OTHERS THEN
        ROLLBACK;
END;
/
