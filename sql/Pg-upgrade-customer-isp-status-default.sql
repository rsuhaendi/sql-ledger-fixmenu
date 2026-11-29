-- Set default isp_status = 'Aktif' untuk customer yang statusnya masih NULL.
-- Customer baru yang di-suspend akan di-set secara manual melalui form.

UPDATE customer SET isp_status = 'Aktif' WHERE isp_status IS NULL;
