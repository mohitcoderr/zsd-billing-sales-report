*&---------------------------------------------------------------------*
*& Report ZSD_BILLING_SALES_REPORT
*&---------------------------------------------------------------------*
*& Sales report based on billing documents (VBRK / VBRP), ALV output.
*& Shows: billing no/item, type, billing date, created on/by, company
*& code, sales org, distribution channel, division, sold-to + name,
*& product, description, qty, unit, net value, currency, plant,
*& sales order/item, order type/date, customer PO no/date, order qty,
*& order unit, order item net value, delivery/item, cancelled flag.
*&
*& Selection: billing no, billing date, sold-to customer, product,
*&            sales org. Sales org OR billing date is mandatory.
*& Target   : SAP S/4HANA (ABAP 7.50 or higher)
*&---------------------------------------------------------------------*
REPORT zsd_billing_sales_report.

TABLES sscrfields.

* Helper fields for SELECT-OPTIONS (DDIC reference gives F4 + labels)
DATA: gv_vbeln TYPE vbrk-vbeln,
      gv_fkdat TYPE vbrk-fkdat,
      gv_kunag TYPE vbrk-kunag,
      gv_matnr TYPE vbrp-matnr,
      gv_vkorg TYPE vbrk-vkorg.

*----------------------------------------------------------------------*
* Selection screen
*----------------------------------------------------------------------*
SELECTION-SCREEN BEGIN OF BLOCK b1 WITH FRAME.
  SELECT-OPTIONS: s_vbeln FOR gv_vbeln,
                  s_fkdat FOR gv_fkdat,
                  s_kunag FOR gv_kunag,
                  s_matnr FOR gv_matnr,
                  s_vkorg FOR gv_vkorg.
SELECTION-SCREEN END OF BLOCK b1.

SELECTION-SCREEN BEGIN OF BLOCK b2 WITH FRAME.
  PARAMETERS p_canc AS CHECKBOX DEFAULT abap_false. "Include cancelled docs
SELECTION-SCREEN END OF BLOCK b2.

*----------------------------------------------------------------------*
* Report class
*----------------------------------------------------------------------*
CLASS lcl_report DEFINITION FINAL.
  PUBLIC SECTION.
    TYPES: BEGIN OF ty_out,
             vbeln TYPE vbrk-vbeln,   "Billing document
             posnr TYPE vbrp-posnr,   "Billing item
             fkart TYPE vbrk-fkart,   "Billing type
             fkdat TYPE vbrk-fkdat,   "Billing date
             erdat TYPE vbrk-erdat,   "Created on
             ernam TYPE vbrk-ernam,   "Created by
             bukrs TYPE vbrk-bukrs,   "Company code
             vkorg TYPE vbrk-vkorg,   "Sales organization
             vtweg TYPE vbrk-vtweg,   "Distribution channel
             spart TYPE vbrk-spart,   "Division
             kunag TYPE vbrk-kunag,   "Sold-to party
             name1 TYPE kna1-name1,   "Sold-to name
             matnr TYPE vbrp-matnr,   "Product
             arktx TYPE vbrp-arktx,   "Description
             fkimg TYPE vbrp-fkimg,   "Billed quantity
             vrkme TYPE vbrp-vrkme,   "Sales unit
             netwr TYPE vbrp-netwr,   "Net value (item)
             waerk TYPE vbrk-waerk,   "Document currency
             werks TYPE vbrp-werks,   "Plant
             aubel TYPE vbrp-aubel,   "Sales order
             aupos TYPE vbrp-aupos,   "Sales order item
             auart TYPE vbak-auart,   "Sales order type
             audat TYPE vbak-audat,   "Sales order date
             bstnk TYPE vbak-bstnk,   "Customer PO number
             bstdk TYPE vbak-bstdk,   "Customer PO date
             kwmeng   TYPE vbap-kwmeng, "Sales order quantity
             so_vrkme TYPE vbap-vrkme,  "Sales order unit
             so_netwr TYPE vbap-netwr,  "Sales order item net value
             so_waerk TYPE vbak-waerk,  "Sales order currency
             vgbel TYPE vbrp-vgbel,   "Delivery
             vgpos TYPE vbrp-vgpos,   "Delivery item
             vgtyp TYPE vbrp-vgtyp,   "Reference doc category (hidden)
             fksto TYPE vbrk-fksto,   "Cancelled flag
           END OF ty_out,
           tt_out TYPE STANDARD TABLE OF ty_out WITH EMPTY KEY.

    CLASS-METHODS check_selection
      RETURNING VALUE(rv_ok) TYPE abap_bool.

    METHODS run.

  PRIVATE SECTION.
    DATA mt_out TYPE tt_out.
    DATA mo_alv TYPE REF TO cl_salv_table.

    METHODS select_data.
    METHODS check_authority.
    METHODS fill_delivery_ref.
    METHODS display_alv.
    METHODS set_column_text
      IMPORTING io_columns TYPE REF TO cl_salv_columns_table
                iv_column  TYPE lvc_fname
                iv_text    TYPE scrtext_l.
    METHODS set_hotspot
      IMPORTING io_columns TYPE REF TO cl_salv_columns_table
                iv_column  TYPE lvc_fname.
    METHODS on_link_click
      FOR EVENT link_click OF cl_salv_events_table
      IMPORTING row column.
ENDCLASS.

CLASS lcl_report IMPLEMENTATION.

  METHOD check_selection.
    " Sales org OR billing date must be entered (performance + scope)
    rv_ok = xsdbool( s_vkorg[] IS NOT INITIAL OR s_fkdat[] IS NOT INITIAL ).
  ENDMETHOD.

  METHOD run.
    select_data( ).

    IF mt_out IS INITIAL.
      MESSAGE 'No billing documents found for the selection' TYPE 'S' DISPLAY LIKE 'W'.
      RETURN.
    ENDIF.

    check_authority( ).

    IF mt_out IS INITIAL.
      MESSAGE 'No authorization to display the selected sales organizations' TYPE 'S' DISPLAY LIKE 'E'.
      RETURN.
    ENDIF.

    fill_delivery_ref( ).
    display_alv( ).
  ENDMETHOD.

  METHOD select_data.
    " Exclude cancelled and cancellation documents unless requested
    DATA lr_fksto TYPE RANGE OF vbrk-fksto.
    DATA lr_sfakn TYPE RANGE OF vbrk-sfakn.

    IF p_canc = abap_false.
      lr_fksto = VALUE #( ( sign = 'I' option = 'EQ' low = space ) ).
      lr_sfakn = VALUE #( ( sign = 'I' option = 'EQ' low = space ) ).
    ENDIF.

    SELECT k~vbeln, p~posnr, k~fkart, k~fkdat, k~erdat, k~ernam,
           k~bukrs, k~vkorg, k~vtweg, k~spart, k~kunag, c~name1,
           p~matnr, p~arktx, p~fkimg, p~vrkme, p~netwr, k~waerk,
           p~werks, p~aubel, p~aupos,
           h~auart, h~audat, h~bstnk, h~bstdk,
           i~kwmeng, i~vrkme AS so_vrkme, i~netwr AS so_netwr,
           h~waerk AS so_waerk,
           p~vgbel, p~vgpos, p~vgtyp,
           k~fksto
      FROM vbrk AS k
      INNER JOIN vbrp AS p
        ON p~vbeln = k~vbeln
      LEFT OUTER JOIN kna1 AS c
        ON c~kunnr = k~kunag
      LEFT OUTER JOIN vbak AS h
        ON h~vbeln = p~aubel
      LEFT OUTER JOIN vbap AS i
        ON  i~vbeln = p~aubel
        AND i~posnr = p~aupos
      WHERE k~vbeln IN @s_vbeln
        AND k~fkdat IN @s_fkdat
        AND k~kunag IN @s_kunag
        AND k~vkorg IN @s_vkorg
        AND p~matnr IN @s_matnr
        AND k~fksto IN @lr_fksto
        AND k~sfakn IN @lr_sfakn
      ORDER BY k~vbeln, p~posnr
      INTO CORRESPONDING FIELDS OF TABLE @mt_out.
  ENDMETHOD.

  METHOD check_authority.
    " Display authorization for billing documents per sales org
    DATA lt_vkorg   TYPE SORTED TABLE OF vbrk-vkorg WITH UNIQUE KEY table_line.
    DATA lv_removed TYPE abap_bool.

    LOOP AT mt_out INTO DATA(ls_out).
      INSERT ls_out-vkorg INTO TABLE lt_vkorg.
    ENDLOOP.

    LOOP AT lt_vkorg INTO DATA(lv_vkorg).
      AUTHORITY-CHECK OBJECT 'V_VBRK_VKO'
        ID 'VKORG' FIELD lv_vkorg
        ID 'ACTVT' FIELD '03'.
      IF sy-subrc <> 0.
        DELETE mt_out WHERE vkorg = lv_vkorg.
        lv_removed = abap_true.
      ENDIF.
    ENDLOOP.

    IF lv_removed = abap_true AND mt_out IS NOT INITIAL.
      MESSAGE 'Some sales organizations were excluded (no display authorization)' TYPE 'S'.
    ENDIF.
  ENDMETHOD.

  METHOD fill_delivery_ref.
    " VBRP-VGBEL is the delivery only for delivery-related billing
    " (VGTYP = 'J'). For order-related billing it is the order, so clear.
    LOOP AT mt_out ASSIGNING FIELD-SYMBOL(<ls_out>) WHERE vgtyp <> 'J'.
      CLEAR: <ls_out>-vgbel, <ls_out>-vgpos.
    ENDLOOP.
  ENDMETHOD.

  METHOD display_alv.
    TRY.
        cl_salv_table=>factory(
          IMPORTING r_salv_table = mo_alv
          CHANGING  t_table      = mt_out ).
      CATCH cx_salv_msg INTO DATA(lx_msg).
        MESSAGE lx_msg->get_text( ) TYPE 'I' DISPLAY LIKE 'E'.
        RETURN.
    ENDTRY.

    " Toolbar: sort, filter, sum, export to Excel, layouts, etc.
    mo_alv->get_functions( )->set_all( abap_true ).

    " Display settings
    DATA(lo_display) = mo_alv->get_display_settings( ).
    lo_display->set_striped_pattern( abap_true ).
    lo_display->set_list_header( |Billing sales report - { lines( mt_out ) } items| ).

    " Allow users to save their own layouts
    DATA(lo_layout) = mo_alv->get_layout( ).
    lo_layout->set_key( VALUE #( report = sy-repid ) ).
    lo_layout->set_save_restriction( if_salv_c_layout=>restrict_none ).
    lo_layout->set_default( abap_true ).

    " Columns
    DATA(lo_columns) = mo_alv->get_columns( ).
    lo_columns->set_optimize( abap_true ).

    TRY.
        " Currency / quantity references
        lo_columns->get_column( 'NETWR' )->set_currency_column( 'WAERK' ).
        lo_columns->get_column( 'FKIMG' )->set_quantity_column( 'VRKME' ).
        lo_columns->get_column( 'SO_NETWR' )->set_currency_column( 'SO_WAERK' ).
        lo_columns->get_column( 'KWMENG' )->set_quantity_column( 'SO_VRKME' ).

        " Hide technical column
        lo_columns->get_column( 'VGTYP' )->set_technical( abap_true ).
      CATCH cx_salv_error ##NO_HANDLER.
    ENDTRY.

    " Clear column headings
    set_column_text( io_columns = lo_columns iv_column = 'VBELN' iv_text = 'Billing Document' ).
    set_column_text( io_columns = lo_columns iv_column = 'POSNR' iv_text = 'Billing Item' ).
    set_column_text( io_columns = lo_columns iv_column = 'ERNAM' iv_text = 'Created By' ).
    set_column_text( io_columns = lo_columns iv_column = 'KUNAG' iv_text = 'Sold-to Party' ).
    set_column_text( io_columns = lo_columns iv_column = 'NAME1' iv_text = 'Customer Name' ).
    set_column_text( io_columns = lo_columns iv_column = 'MATNR' iv_text = 'Product' ).
    set_column_text( io_columns = lo_columns iv_column = 'ARKTX' iv_text = 'Description' ).
    set_column_text( io_columns = lo_columns iv_column = 'AUBEL' iv_text = 'Sales Order' ).
    set_column_text( io_columns = lo_columns iv_column = 'AUPOS' iv_text = 'Sales Order Item' ).
    set_column_text( io_columns = lo_columns iv_column = 'AUART' iv_text = 'Order Type' ).
    set_column_text( io_columns = lo_columns iv_column = 'AUDAT' iv_text = 'Order Date' ).
    set_column_text( io_columns = lo_columns iv_column = 'BSTNK' iv_text = 'Customer PO Number' ).
    set_column_text( io_columns = lo_columns iv_column = 'BSTDK' iv_text = 'Customer PO Date' ).
    set_column_text( io_columns = lo_columns iv_column = 'KWMENG' iv_text = 'Order Quantity' ).
    set_column_text( io_columns = lo_columns iv_column = 'SO_VRKME' iv_text = 'Order Unit' ).
    set_column_text( io_columns = lo_columns iv_column = 'SO_NETWR' iv_text = 'Order Item Net Value' ).
    set_column_text( io_columns = lo_columns iv_column = 'SO_WAERK' iv_text = 'Order Currency' ).
    set_column_text( io_columns = lo_columns iv_column = 'VGBEL' iv_text = 'Delivery' ).
    set_column_text( io_columns = lo_columns iv_column = 'VGPOS' iv_text = 'Delivery Item' ).
    set_column_text( io_columns = lo_columns iv_column = 'FKSTO' iv_text = 'Cancelled' ).

    " Click-through to VF03 / VA03 / VL03N
    set_hotspot( io_columns = lo_columns iv_column = 'VBELN' ).
    set_hotspot( io_columns = lo_columns iv_column = 'AUBEL' ).
    set_hotspot( io_columns = lo_columns iv_column = 'VGBEL' ).

    SET HANDLER on_link_click FOR mo_alv->get_event( ).

    mo_alv->display( ).
  ENDMETHOD.

  METHOD set_column_text.
    TRY.
        DATA(lo_column) = io_columns->get_column( iv_column ).
        lo_column->set_long_text( iv_text ).
        lo_column->set_medium_text( CONV scrtext_m( iv_text ) ).
        lo_column->set_short_text( CONV scrtext_s( iv_text ) ).
      CATCH cx_salv_not_found ##NO_HANDLER.
    ENDTRY.
  ENDMETHOD.

  METHOD set_hotspot.
    TRY.
        DATA(lo_column) = CAST cl_salv_column_table( io_columns->get_column( iv_column ) ).
        lo_column->set_cell_type( if_salv_c_cell_type=>hotspot ).
      CATCH cx_salv_not_found ##NO_HANDLER.
    ENDTRY.
  ENDMETHOD.

  METHOD on_link_click.
    READ TABLE mt_out INTO DATA(ls_out) INDEX row.
    IF sy-subrc <> 0.
      RETURN.
    ENDIF.

    TRY.
        CASE column.
          WHEN 'VBELN'.
            SET PARAMETER ID 'VF' FIELD ls_out-vbeln.
            CALL TRANSACTION 'VF03' WITH AUTHORITY-CHECK AND SKIP FIRST SCREEN.

          WHEN 'AUBEL'.
            IF ls_out-aubel IS NOT INITIAL.
              SET PARAMETER ID 'AUN' FIELD ls_out-aubel.
              CALL TRANSACTION 'VA03' WITH AUTHORITY-CHECK AND SKIP FIRST SCREEN.
            ENDIF.

          WHEN 'VGBEL'.
            IF ls_out-vgbel IS NOT INITIAL.
              SET PARAMETER ID 'VL' FIELD ls_out-vgbel.
              CALL TRANSACTION 'VL03N' WITH AUTHORITY-CHECK AND SKIP FIRST SCREEN.
            ENDIF.
        ENDCASE.
      CATCH cx_sy_authorization_error.
        MESSAGE 'No authorization for the transaction' TYPE 'S' DISPLAY LIKE 'E'.
    ENDTRY.
  ENDMETHOD.

ENDCLASS.

*----------------------------------------------------------------------*
* Events
*----------------------------------------------------------------------*
INITIALIZATION.
  " Default billing date: first day of current month to today
  s_fkdat[] = VALUE #( ( sign   = 'I'
                         option = 'BT'
                         low    = |{ sy-datum(6) }01|
                         high   = sy-datum ) ).

AT SELECTION-SCREEN.
  " Check only when the user executes (F8 / print / background job)
  IF sscrfields-ucomm = 'ONLI' OR sscrfields-ucomm = 'PRIN' OR sscrfields-ucomm = 'SJOB'.
    IF lcl_report=>check_selection( ) = abap_false.
      MESSAGE 'Enter at least a Sales Organization or a Billing Date' TYPE 'E'.
    ENDIF.
  ENDIF.

START-OF-SELECTION.
  " Safety check (e.g. variant run in background)
  IF lcl_report=>check_selection( ) = abap_false.
    MESSAGE 'Enter at least a Sales Organization or a Billing Date' TYPE 'S' DISPLAY LIKE 'E'.
    RETURN.
  ENDIF.

  NEW lcl_report( )->run( ).
