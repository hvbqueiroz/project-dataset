-- Run from the project root or preset pd_data_root to the absolute data directory.

SET VARIABLE pd_data_root = coalesce(getvariable('pd_data_root'), 'data');

CREATE SCHEMA IF NOT EXISTS "tpch";

CREATE OR REPLACE VIEW "tpch"."region" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/tpch/sf0.1/parquet/region/region.parquet')]);

CREATE OR REPLACE VIEW "tpch"."nation" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/tpch/sf0.1/parquet/nation/nation.parquet')]);

CREATE OR REPLACE VIEW "tpch"."customer" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/tpch/sf0.1/parquet/customer/customer.parquet')]);

CREATE OR REPLACE VIEW "tpch"."orders" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/tpch/sf0.1/parquet/orders/orders.parquet')]);

CREATE OR REPLACE VIEW "tpch"."lineitem" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/tpch/sf0.1/parquet/lineitem/lineitem.parquet')]);

CREATE OR REPLACE VIEW "tpch"."part" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/tpch/sf0.1/parquet/part/part.parquet')]);

CREATE OR REPLACE VIEW "tpch"."supplier" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/tpch/sf0.1/parquet/supplier/supplier.parquet')]);

CREATE OR REPLACE VIEW "tpch"."partsupp" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/tpch/sf0.1/parquet/partsupp/partsupp.parquet')]);

CREATE SCHEMA IF NOT EXISTS "contoso";

CREATE OR REPLACE VIEW "contoso"."currencyexchange" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/contoso/1m/parquet/currencyexchange/currencyexchange.parquet')]);

CREATE OR REPLACE VIEW "contoso"."customer" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/contoso/1m/parquet/customer/customer.parquet')]);

CREATE OR REPLACE VIEW "contoso"."date" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/contoso/1m/parquet/date/date.parquet')]);

CREATE OR REPLACE VIEW "contoso"."orderrows" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/contoso/1m/parquet/orderrows/orderrows.parquet')]);

CREATE OR REPLACE VIEW "contoso"."orders" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/contoso/1m/parquet/orders/orders.parquet')]);

CREATE OR REPLACE VIEW "contoso"."product" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/contoso/1m/parquet/product/product.parquet')]);

CREATE OR REPLACE VIEW "contoso"."sales" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/contoso/1m/parquet/sales/sales.parquet')]);

CREATE OR REPLACE VIEW "contoso"."store" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/contoso/1m/parquet/store/store.parquet')]);

CREATE SCHEMA IF NOT EXISTS "wwi";

CREATE OR REPLACE VIEW "wwi"."application_cities" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/application_cities/application_cities.parquet')]);

CREATE OR REPLACE VIEW "wwi"."application_countries" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/application_countries/application_countries.parquet')]);

CREATE OR REPLACE VIEW "wwi"."application_deliverymethods" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/application_deliverymethods/application_deliverymethods.parquet')]);

CREATE OR REPLACE VIEW "wwi"."application_paymentmethods" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/application_paymentmethods/application_paymentmethods.parquet')]);

CREATE OR REPLACE VIEW "wwi"."application_people" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/application_people/application_people.parquet')]);

CREATE OR REPLACE VIEW "wwi"."application_stateprovinces" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/application_stateprovinces/application_stateprovinces.parquet')]);

CREATE OR REPLACE VIEW "wwi"."application_systemparameters" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/application_systemparameters/application_systemparameters.parquet')]);

CREATE OR REPLACE VIEW "wwi"."application_transactiontypes" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/application_transactiontypes/application_transactiontypes.parquet')]);

CREATE OR REPLACE VIEW "wwi"."purchasing_purchaseorderlines" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/purchasing_purchaseorderlines/purchasing_purchaseorderlines.parquet')]);

CREATE OR REPLACE VIEW "wwi"."purchasing_purchaseorders" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/purchasing_purchaseorders/purchasing_purchaseorders.parquet')]);

CREATE OR REPLACE VIEW "wwi"."purchasing_suppliercategories" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/purchasing_suppliercategories/purchasing_suppliercategories.parquet')]);

CREATE OR REPLACE VIEW "wwi"."purchasing_suppliers" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/purchasing_suppliers/purchasing_suppliers.parquet')]);

CREATE OR REPLACE VIEW "wwi"."purchasing_suppliertransactions" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/purchasing_suppliertransactions/purchasing_suppliertransactions.parquet')]);

CREATE OR REPLACE VIEW "wwi"."sales_buyinggroups" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/sales_buyinggroups/sales_buyinggroups.parquet')]);

CREATE OR REPLACE VIEW "wwi"."sales_customercategories" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/sales_customercategories/sales_customercategories.parquet')]);

CREATE OR REPLACE VIEW "wwi"."sales_customers" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/sales_customers/sales_customers.parquet')]);

CREATE OR REPLACE VIEW "wwi"."sales_customertransactions" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/sales_customertransactions/sales_customertransactions.parquet')]);

CREATE OR REPLACE VIEW "wwi"."sales_invoicelines" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/sales_invoicelines/sales_invoicelines.parquet')]);

CREATE OR REPLACE VIEW "wwi"."sales_invoices" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/sales_invoices/sales_invoices.parquet')]);

CREATE OR REPLACE VIEW "wwi"."sales_orderlines" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/sales_orderlines/sales_orderlines.parquet')]);

CREATE OR REPLACE VIEW "wwi"."sales_orders" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/sales_orders/sales_orders.parquet')]);

CREATE OR REPLACE VIEW "wwi"."sales_specialdeals" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/sales_specialdeals/sales_specialdeals.parquet')]);

CREATE OR REPLACE VIEW "wwi"."warehouse_coldroomtemperatures" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/warehouse_coldroomtemperatures/warehouse_coldroomtemperatures.parquet')]);

CREATE OR REPLACE VIEW "wwi"."warehouse_colors" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/warehouse_colors/warehouse_colors.parquet')]);

CREATE OR REPLACE VIEW "wwi"."warehouse_packagetypes" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/warehouse_packagetypes/warehouse_packagetypes.parquet')]);

CREATE OR REPLACE VIEW "wwi"."warehouse_stockgroups" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/warehouse_stockgroups/warehouse_stockgroups.parquet')]);

CREATE OR REPLACE VIEW "wwi"."warehouse_stockitemholdings" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/warehouse_stockitemholdings/warehouse_stockitemholdings.parquet')]);

CREATE OR REPLACE VIEW "wwi"."warehouse_stockitems" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/warehouse_stockitems/warehouse_stockitems.parquet')]);

CREATE OR REPLACE VIEW "wwi"."warehouse_stockitemstockgroups" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/warehouse_stockitemstockgroups/warehouse_stockitemstockgroups.parquet')]);

CREATE OR REPLACE VIEW "wwi"."warehouse_stockitemtransactions" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/warehouse_stockitemtransactions/warehouse_stockitemtransactions.parquet')]);

CREATE OR REPLACE VIEW "wwi"."warehouse_vehicletemperatures" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/wwi/base/parquet/warehouse_vehicletemperatures/warehouse_vehicletemperatures.parquet')]);

CREATE SCHEMA IF NOT EXISTS "finance";

CREATE OR REPLACE VIEW "finance"."exchange" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/finance/small/parquet/exchange/exchange.parquet')]);

CREATE OR REPLACE VIEW "finance"."security" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/finance/small/parquet/security/security.parquet')]);

CREATE OR REPLACE VIEW "finance"."account" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/finance/small/parquet/account/account.parquet')]);

CREATE OR REPLACE VIEW "finance"."daily_price" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/finance/small/parquet/daily_price/daily_price.parquet')]);

CREATE OR REPLACE VIEW "finance"."quote" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/finance/small/parquet/quote/quote.parquet')]);

CREATE OR REPLACE VIEW "finance"."trade" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/finance/small/parquet/trade/trade.parquet')]);

CREATE SCHEMA IF NOT EXISTS "iot";

CREATE OR REPLACE VIEW "iot"."site" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/iot/small/parquet/site/site.parquet')]);

CREATE OR REPLACE VIEW "iot"."device_model" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/iot/small/parquet/device_model/device_model.parquet')]);

CREATE OR REPLACE VIEW "iot"."device" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/iot/small/parquet/device/device.parquet')]);

CREATE OR REPLACE VIEW "iot"."reading" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/iot/small/parquet/reading/reading.parquet')]);

CREATE OR REPLACE VIEW "iot"."alert" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/iot/small/parquet/alert/alert.parquet')]);

CREATE OR REPLACE VIEW "iot"."maintenance" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/iot/small/parquet/maintenance/maintenance.parquet')]);

CREATE SCHEMA IF NOT EXISTS "synthea";

CREATE OR REPLACE VIEW "synthea"."allergies" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/allergies/allergies.parquet')]);

CREATE OR REPLACE VIEW "synthea"."careplans" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/careplans/careplans.parquet')]);

CREATE OR REPLACE VIEW "synthea"."claims" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/claims/claims.parquet')]);

CREATE OR REPLACE VIEW "synthea"."claims_transactions" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/claims_transactions/claims_transactions.parquet')]);

CREATE OR REPLACE VIEW "synthea"."conditions" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/conditions/conditions.parquet')]);

CREATE OR REPLACE VIEW "synthea"."devices" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/devices/devices.parquet')]);

CREATE OR REPLACE VIEW "synthea"."encounters" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/encounters/encounters.parquet')]);

CREATE OR REPLACE VIEW "synthea"."imaging_studies" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/imaging_studies/imaging_studies.parquet')]);

CREATE OR REPLACE VIEW "synthea"."immunizations" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/immunizations/immunizations.parquet')]);

CREATE OR REPLACE VIEW "synthea"."medications" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/medications/medications.parquet')]);

CREATE OR REPLACE VIEW "synthea"."observations" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/observations/observations.parquet')]);

CREATE OR REPLACE VIEW "synthea"."organizations" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/organizations/organizations.parquet')]);

CREATE OR REPLACE VIEW "synthea"."patients" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/patients/patients.parquet')]);

CREATE OR REPLACE VIEW "synthea"."payer_transitions" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/payer_transitions/payer_transitions.parquet')]);

CREATE OR REPLACE VIEW "synthea"."payers" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/payers/payers.parquet')]);

CREATE OR REPLACE VIEW "synthea"."procedures" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/procedures/procedures.parquet')]);

CREATE OR REPLACE VIEW "synthea"."providers" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/providers/providers.parquet')]);

CREATE OR REPLACE VIEW "synthea"."supplies" AS
SELECT * FROM read_parquet([concat(getvariable('pd_data_root'), '/synthea/small/parquet/supplies/supplies.parquet')]);
