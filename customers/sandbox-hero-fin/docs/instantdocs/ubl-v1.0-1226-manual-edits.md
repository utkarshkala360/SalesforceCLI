# UBL application forms: manual edits for version UBL_VER 1.0/1226

For: **APP Form Entity V2-HFCL UBL** (`a4mBg0000002A6XIAU`) and **App Form Individual V3 UBL** (`a4mBg00000029f7IAA`) in Hero Fin – Sandbox (UAT).
Source: "New Document" (UBL application form shared by Gautam). Start from the **current active version** of each template and make the same 6 edits in both, unless a step says otherwise.
No merge tags change, so the template query stays as it is.

## 1. Header version (both)

Double-click the header (top right). Replace `UBL/Ver 3.1/0426` with:

```
UBL_VER 1.0/1226
```

## 2. Subheading under the title (both)

Click into the title text box "LOAN APPLICATION FORM - UBL", put the cursor at the end, press Enter and type:

```
UN-SECURED BUSINESS LOAN
```

Format: Arial, bold, 10 pt, same grey as the title, centred. Drag the box's bottom edge down about 0.6 cm so the line shows. Keep it clear of the Hero FinCorp logo and of "Application No.".

## 3. New section K: Schedule of Charges (both)

Where: after the **J) DOCUMENTS SUBMITTED** table, before **DECLARATION:**.

- **Heading:** copy the "J) DOCUMENTS SUBMITTED" heading line and paste it below the J table, so the font, colour and underline match.
  - **Entity** types its letters as text: change it to `K.) SCHEDULE OF CHARGES`.
  - **Individual** gets its letter from an auto-number field: keep the field and change only the text after it to `) SCHEDULE OF CHARGES`. The letter K appears by itself. (Press Alt+F9, or Option+F9 on a Mac, to see the field codes.)
- **Table:** 2 columns, full width like the J table. Rows that span both columns are marked "(merged)". Bold where shown.

| Type of Transaction                                                                                                          | Charges (In INR)                                                                                                                                                                                                                                                                                                           |
| ---------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **A. FEES / CHARGES** (merged)                                                                                               |                                                                                                                                                                                                                                                                                                                            |
| Processing Fee (Non-Refundable)                                                                                              | Up to 4% of sanctioned loan amount + Applicable Taxes                                                                                                                                                                                                                                                                      |
| Verification Charges                                                                                                         | Loan Amount grid as per below:<br>Up to INR. 14.99 Lacs: INR 2,000 + Applicable Taxes<br>>= 15 Lacs up to 24.99 Lacs: INR 10,000 + Applicable Taxes<br>>= 25 Lacs up to 29.99 Lacs: INR 20,000 + Applicable Taxes<br>>=30 Lacs up to 34.99 Lacs: INR 25,000 + Applicable Taxes<br>>=35 Lacs: INR 30,000 + Applicable Taxes |
| No Touch Charge                                                                                                              | Loan Amount grid as per below:<br>Up to INR. 14.99 Lacs: INR 10,000 + Applicable Taxes<br>>= 15 Lacs up to 24.99 Lacs: INR 20,000 +Applicable Taxes<br>>= 25 Lacs up to 29.99 Lacs: INR 30,000 + Applicable Taxes<br>>=30 Lacs up to 34.99 Lacs: INR 35,000 + Applicable Taxes<br>>=35 Lacs: INR 40,000 + Applicable Taxes |
| Pre-EMI (to be collected along with 1st Instalment)                                                                          | Gap Days interest from the date of Payment remittance to the Customer till commencement of First instalment date                                                                                                                                                                                                           |
| Stamp Duty Charges                                                                                                           | Face value of Stamp Paper + Applicable Taxes.                                                                                                                                                                                                                                                                              |
| IU Reporting Charges                                                                                                         | IU Reporting Charges +Applicable Taxes<br>IU reporting charges will be accrued and billed to the Customer's account on an annual basis, commencing post-disbursement. For detailed information on the fee structure, please refer the IU Section on NeSL website at https://nesl.co.in/                                    |
| **\*For other Fees & charges applicable, kindly refer to the Schedule of charges as displayed on the HFCL website** (merged) |                                                                                                                                                                                                                                                                                                                            |
| **PRICING GRID** (merged)                                                                                                    |                                                                                                                                                                                                                                                                                                                            |
| Minimum Loan Amount                                                                                                          | INR 5 Lakhs                                                                                                                                                                                                                                                                                                                |
| Maximum Loan Amount                                                                                                          | INR 50 Lakhs                                                                                                                                                                                                                                                                                                               |
| Minimum Interest Rate                                                                                                        | 14%                                                                                                                                                                                                                                                                                                                        |
| Maximum Interest Rate                                                                                                        | Up to 30%                                                                                                                                                                                                                                                                                                                  |

Make the header row (Type of Transaction / Charges (In INR)) bold. Each "<br>" in the table above is a new line inside the cell.

## 4. New section L: Features (both)

- **Heading**, same method as K: `L.) FEATURE OF UNSECURED BUSINESS LOAN FACILITY` (Entity) or the field followed by `) FEATURE OF UNSECURED BUSINESS LOAN FACILITY` (Individual).
- **Line under the heading** (bold):

```
Nature of Product: Loan (Unsecured Term Loan for business purposes)
```

- **Table:** 3 columns, all bold, as in New Document.

| **Sl. No.** | **Feature**       | **Details**                                                                                                             |
| ----------- | ----------------- | ----------------------------------------------------------------------------------------------------------------------- |
| **1**       | **Purpose**       | **For business use only, such as working capital, expansion, purchase of assets or other business expenses.**           |
| **2**       | **Who Can Apply** | **MSMEs: Proprietorships/Individuals, Partnership firms, LLPs, private limited companies and Public limited companies** |
| **3**       | **Age**           | **Minimum 25 years. Maximum 65 years at loan maturity**                                                                 |
| **4**       | **Tenure**        | **12 to 60 months (above 48 months for eligible customers only)**                                                       |
| **5**       | **Security**      | **No collateral**                                                                                                       |
| **6**       | **Repayment**     | **Monthly EMIs from the business bank account**                                                                         |

## 5. New section M: Benefits (both)

- **Heading**, same method: `M.) BENEFITS OF AVAILING UN-SECURED BUSINESS LOAN FACILITY` (Entity) or the field followed by `) BENEFITS OF AVAILING UN-SECURED BUSINESS LOAN FACILITY` (Individual).
- **Bullet list** (the text before each colon is bold):

- **No Collateral Required:** Access business financing without pledging property or other assets as security.
- **Improved Cash Flow:** Helps businesses manage working capital requirements and day-to-day operational expenses.
- **Business Expansion**: Supports business growth, expansion into new markets and increased business operations.
- **Flexible Loan Tenure:** Repayment tenure ranging from 12 to 60 months, subject to eligibility.
- **Easy Monthly Repayment:** Convenient repayment through Equated Monthly Instalments (EMIs).
- **Inventory and Stock Management:** Helps businesses purchase inventory, maintain stock levels and meet seasonal demand.
- **Business Asset Purchase:** Supports the purchase of machinery, equipment and other business-related assets.
- **Timely Business Payments:** Helps businesses meet supplier payments, employee salaries and other operational expenses.
- **Business Growth Opportunities:** Enables businesses to accept larger orders and explore new business opportunities.
- **Reduced Working Capital Gaps:** Provides financial support to manage short-term cash flow gaps and maintain business continuity.

## 6. Declaration (both)

Don't retype the whole paragraph: the two "Know Your Customer Documentation Checklist" links would be lost. Make these edits in place:

1. **Delete the whole of old point (b)**, from "(b) I/We authorize/consent to HFCL, its various service providers or agents, including for marketing…" up to and including "…will not be applicable for such communication/calls/SMSs received from HFCL, its employees, agents and/or associates." (the NDNC/marketing consent), stopping just before "(c) I/We shall submit".
2. In the point "I/We shall submit, sign and execute the loan agreement…", change **"…required by HFCL at any point of time…"** to **"…required by HFCL, post purpose specification at any point of time…"**.
3. **Change the letters** to match New Document. It skips (j) and (t) on purpose; your decision was to copy its letters exactly.

| Point starts with                                                                                | Old letter | New letter      |
| ------------------------------------------------------------------------------------------------ | ---------- | --------------- |
| I/We declare that all the particulars…                                                           | a)         | a) (no change)  |
| I/We shall submit, sign and execute the loan agreement…                                          | (c)        | (b)             |
| I/We fully acknowledge that the processing fee…                                                  | (d)        | (c)             |
| I/We hereby expressly consent to and authorize HFCL to collect…                                  | (e)        | (d)             |
| I/We hereby give my/our consent to HFCL to disclose…                                             | (f )       | (e )            |
| I/We shall indemnify HFCL…                                                                       | (g)        | (f)             |
| The use of above information shall not amount to violation… (inside the indemnify point)         | (h)        | (h) (no change) |
| I/We have read and understood the privacy policy…                                                | (i)        | (g)             |
| I/We confirm & agree that by signing this Application form…                                      | (j)        | (h)             |
| I/We have no objection to give the documents required as per KYC…                                | (k)        | (i)             |
| I/We have no insolvency proceedings initiated…                                                   | (l)        | (k)             |
| I/We hereby declare/confirm that the loan amount shall be used…                                  | (m)        | (l)             |
| I/We hereby acknowledge that sanction/disbursement…                                              | (n)        | (m)             |
| I/We confirm that no cash/blank cheque…                                                          | (o)        | (n)             |
| I/We or any Person associated with me/us…                                                        | (p)        | (o)             |
| In case of any incorrect data/information…                                                       | (q)        | (p)             |
| I/We acknowledge that HFCL adopts interest rate/pricing methodology…                             | (r)        | (q)             |
| I/We hereby give specific consent to HFCL for disclosing/submitting the 'financial information'… | (s)        | (r)             |
| I/We hereby agrees and undertakes that in the event of any change/update in the KYC…             | (t)        | (s)             |
| I hereby ensure that the Aadhar shared with HFCL is masked…                                      | (u)        | (u) (no change) |
| I/We hereby give my/our consent to HFCL for conducting offline verification…                     | (v)        | (v) (no change) |
| I expressly consent Lender to process and publish the information…                               | (w)        | (w) (no change) |

4. **Individual only:** in point (u), change "Aadhaar shared with HFCL" to **"Aadhar shared with HFCL"**, the spelling New Document uses. (Entity already says "Aadhar".)

## 7. Notes (both)

Under **Note:** (the numbered list just before the signature box, not the one in the Acknowledgement Slip), replace the list with these 6 points, in this order. Keep the automatic numbering, so they come out as 1–6:

1. The IMD/Processing Fees is a non-refundable fee and is collected by HFCL for the purpose of appraising the Loan Application form for the Facility and the same is independent of the outcome/result of such appraisal.
2. HFCL adopts interest rate/ pricing methodology based on various risks associated with the type of Facility, cost of funds, tenor of the loan, type & value of Security, Facility amount etc. Further, HFCL periodically reviews the rate of interest and product features offered by it with those offered by its competitors. For a Borrower, an additional risk premium may be included in the pricing based on the credit risk associated with the Borrower which is a function of the Borrower's credit history, credit information, internal rating along with other factors like the Borrower's source of income, professional experience etc. Accordingly, the applicable rate of interest may be different for different categories of Borrowers and may differ from one facility to other facility
3. Application forms complete in all respects will be processed within 90 days from the date of receipt of Application Form.
4. Wherever any additional information / documents is required to process the application form, the same shall be intimated to the applicant in due course
5. **Originated and serviced by Hero Fincorp Limited. All loans at the sole discretion of Hero Fincorp Limited**
6. **Do not sign this form if its blank. Please ensure all relevant sections and documents are completely filled to your satisfaction and then only sign the form**

Compared with the current list: "For Fees & charges applicable…" is removed; "The rates of interest will be different…" is replaced by point 2 above; "Originated…" and "Do not sign…" become numbered points 5 and 6 (bold) and lose their `*` and `**` markers.

## Check before publishing

- [ ] Header shows `UBL_VER 1.0/1226`
- [ ] Subheading visible in the title box
- [ ] Sections run A to M (Individual: the letters come from the field, so check them after Ctrl+A, F9)
- [ ] The Declaration links still work; the letters match the table
- [ ] Notes numbered 1–6; the Acknowledgement Slip is unchanged
- [ ] No `{` or `}` typed into the new text (the engine would read it as a tag)

Reference copy: inactive versions with all these edits are already on both templates (Entity `068Bg00000FAnEwIAL`, Individual `068Bg00000FAoNtIAL`). You can open them to compare.
