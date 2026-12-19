// Copyright (c) 2026 WSO2 LLC. (https://www.wso2.com).
//
// WSO2 LLC. licenses this file to you under the Apache License,
// Version 2.0 (the "License"); you may not use this file except
// in compliance with the License.
// You may obtain a copy of the License at
//
// http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing,
// software distributed under the License is distributed on an
// "AS IS" BASIS, WITHOUT WARRANTIES OR CONDITIONS OF ANY
// KIND, either express or implied.  See the License for the
// specific language governing permissions and limitations
// under the License.
import { Box, Button } from "@wso2/oxygen-ui";
import { Plus } from "@wso2/oxygen-ui-icons-react";

import type { EmergencyContact, PersonalDetails } from "@/types/types";
import { fullRowSx, pillButtonSx } from "@utils/styles";
import {
  ListItem,
  Section,
  SelectInput,
  TextInput,
} from "@view/applications/components/FormInputs";
import {
  GENDERS,
  MAX_CONTACTS,
  type Problems,
  TITLES,
} from "@view/applications/onboardingDocuments";

const emptyContact = (): EmergencyContact => ({
  name: "",
  relationship: "",
  mobile: "",
  telephone: "",
});

interface PersonalDetailsFormProps {
  details: PersonalDetails;
  onChange: (next: PersonalDetails) => void;
  // The problem with each field, by field name; only what should be shown.
  errors: Problems;
  disabled: boolean;
}

// The personal details a new joiner fills in, in five groups. A * marks what is required to mark the documents complete.
const PersonalDetailsForm = ({ details, onChange, errors, disabled }: PersonalDetailsFormProps) => {
  const update = (patch: Partial<PersonalDetails>) => onChange({ ...details, ...patch });
  const text = (
    field:
      | "personalPhone"
      | "residentNumber"
      | "addressLine1"
      | "addressLine2"
      | "city"
      | "stateOrProvince"
      | "postalCode"
      | "country",
  ) =>
    ({
      value: details[field] ?? "",
      onChange: (value: string) => update({ [field]: value }),
      error: errors[field],
      disabled,
    }) as const;
  const required = (
    field:
      | "firstName"
      | "lastName"
      | "fullName"
      | "nicOrPassport"
      | "dob"
      | "nationality"
      | "title"
      | "gender",
  ) =>
    ({
      value: details[field],
      onChange: (value: string) => update({ [field]: value }),
      error: errors[field],
      disabled,
      required: true,
    }) as const;
  const setContact = (index: number, patch: Partial<EmergencyContact>) =>
    update({
      emergencyContacts: details.emergencyContacts.map((c, at) =>
        at === index ? { ...c, ...patch } : c,
      ),
    });

  return (
    <Box>
      <Section title="Identity">
        <SelectInput label="Title" span={4} options={TITLES} {...required("title")} />
        <TextInput label="First name" span={4} {...required("firstName")} />
        <TextInput label="Last name" span={4} {...required("lastName")} />
        <TextInput label="Full name" span={8} {...required("fullName")} />
        <TextInput label="NIC or passport number" span={4} {...required("nicOrPassport")} />
      </Section>

      <Section title="Birth & nationality">
        <TextInput label="Date of birth" type="date" span={4} {...required("dob")} />
        <SelectInput label="Gender" span={4} options={GENDERS} {...required("gender")} />
        <TextInput label="Nationality" span={4} {...required("nationality")} />
      </Section>

      <Section title="Contact">
        <TextInput label="Personal phone" {...text("personalPhone")} />
        <TextInput label="Resident phone" {...text("residentNumber")} />
      </Section>

      <Section title="Address">
        <TextInput label="Address line 1" span={12} {...text("addressLine1")} />
        <TextInput label="Address line 2" span={12} {...text("addressLine2")} />
        <TextInput label="City" span={4} {...text("city")} />
        <TextInput label="State or province" span={4} {...text("stateOrProvince")} />
        <TextInput label="Postal code" span={4} {...text("postalCode")} />
        <TextInput label="Country" span={4} {...text("country")} />
      </Section>

      <Section
        title="Emergency contacts"
        note={`Up to ${MAX_CONTACTS} people we can call in an emergency. Each needs a different mobile number.`}
      >
        {details.emergencyContacts.map((contact, index) => (
          // The contacts have no id, and the inputs below are controlled, so the position is the key.
          <ListItem
            key={index}
            title={`Contact ${index + 1}`}
            canRemove
            disabled={disabled}
            onRemove={() =>
              update({
                emergencyContacts: details.emergencyContacts.filter((_, at) => at !== index),
              })
            }
          >
            <TextInput
              label="Name"
              required
              span={6}
              value={contact.name}
              onChange={(v) => setContact(index, { name: v })}
              disabled={disabled}
            />
            <TextInput
              label="Relationship"
              required
              span={6}
              value={contact.relationship}
              onChange={(v) => setContact(index, { relationship: v })}
              disabled={disabled}
            />
            <TextInput
              label="Mobile"
              required
              span={6}
              value={contact.mobile}
              onChange={(v) => setContact(index, { mobile: v })}
              disabled={disabled}
            />
            <TextInput
              label="Telephone"
              span={6}
              value={contact.telephone ?? ""}
              onChange={(v) => setContact(index, { telephone: v })}
              disabled={disabled}
            />
          </ListItem>
        ))}
        {errors.emergencyContacts && (
          <Box sx={{ ...fullRowSx, color: "error.main", fontSize: "0.8rem" }}>
            {errors.emergencyContacts}
          </Box>
        )}
        {details.emergencyContacts.length < MAX_CONTACTS && (
          <Box sx={fullRowSx}>
            <Button
              variant="outlined"
              startIcon={<Plus size={16} />}
              disabled={disabled}
              onClick={() =>
                update({ emergencyContacts: [...details.emergencyContacts, emptyContact()] })
              }
              sx={{ ...pillButtonSx, px: 2.5 }}
            >
              Add a contact
            </Button>
          </Box>
        )}
      </Section>
    </Box>
  );
};

export default PersonalDetailsForm;
